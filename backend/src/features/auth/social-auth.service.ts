import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Language, Prisma, Role } from '@prisma/client';
import appleSignin from 'apple-signin-auth';
import { OAuth2Client } from 'google-auth-library';
import {
  AuthErrors,
  CommonSuccess,
} from '../../common/constants/response.constants';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { AuthSessionService } from './auth-session.service';
import { SocialLoginDto } from './dto/auth.dto';
import { SessionRevocationService } from './session-revocation.service';

const AUTH_USER_INCLUDE = {
  vendorMemberships: {
    include: {
      vendor: true,
    },
  },
  driver: {
    select: { isApproved: true, status: true, avatar: true },
  },
} as const;

export interface VerifiedSocialProfile {
  sub: string;
  email?: string;
  name?: string;
  emailVerified?: boolean;
  exp?: number;
}

@Injectable()
export class SocialAuthService {
  private readonly logger = new Logger(SocialAuthService.name);
  private readonly googleClient = new OAuth2Client();
  private readonly revocation: SessionRevocationService;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
    private readonly authSession: AuthSessionService,
    @Optional() redis?: RedisService,
    @Optional() socketService?: SocketService,
    @Optional() sessionRevocation?: SessionRevocationService,
  ) {
    this.revocation =
      sessionRevocation ??
      new SessionRevocationService(prisma, redis, socketService, config);
  }

  async verifyGoogleToken(idToken: string): Promise<VerifiedSocialProfile> {
    try {
      const audiences = this.parseAudiences('GOOGLE_CLIENT_IDS');
      if (audiences.length === 0) {
        throw new Error('GOOGLE_CLIENT_IDS is not configured');
      }
      const ticket = await this.googleClient.verifyIdToken({
        idToken,
        audience: audiences,
      });
      const payload = ticket.getPayload();
      if (!payload) {
        throw new UnauthorizedException(AuthErrors.NO_PAYLOAD_FOUND);
      }
      return {
        sub: payload.sub,
        email: payload.email,
        name: payload.name,
        emailVerified: payload.email_verified === true,
        exp: payload.exp,
      };
    } catch (error) {
      this.logger.error(
        `Google token verification failed: ${error instanceof Error ? error.message : String(error)}`,
      );
      throw new UnauthorizedException(AuthErrors.INVALID_GOOGLE_TOKEN);
    }
  }

  async verifyAppleToken(idToken: string): Promise<VerifiedSocialProfile> {
    try {
      const audiences = this.parseAudiences('APPLE_CLIENT_IDS');
      if (audiences.length === 0) {
        throw new Error('APPLE_CLIENT_IDS is not configured');
      }
      const payload = await appleSignin.verifyIdToken(idToken, {
        audience: audiences,
        ignoreExpiration: false,
      });
      return {
        sub: payload.sub,
        email: payload.email,
        // Apple only includes `email` for addresses it has verified at
        // authorization time, and it may omit `email_verified` entirely.
        // Reject only an explicit false; treat true/"true"/absent as verified.
        emailVerified:
          payload.email_verified !== false &&
          payload.email_verified !== 'false',
        exp: payload.exp != null ? Number(payload.exp) : undefined,
      };
    } catch (error) {
      this.logger.error(
        `Apple token verification failed: ${error instanceof Error ? error.message : String(error)}`,
      );
      throw new UnauthorizedException(AuthErrors.INVALID_APPLE_TOKEN);
    }
  }

  async socialLogin(
    dto: SocialLoginDto,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    this.logger.log(`Social login attempt for: ${dto.provider}`);

    const profile = await this.verifySocialToken(dto.provider, dto.idToken);
    const providerAccountId = profile.sub;
    const emailVerified = profile.emailVerified === true;
    const name = profile.name || dto.name;

    if (profile.email && !emailVerified) {
      this.logger.warn(
        `Social login rejected: provider email not verified (${dto.provider})`,
      );
      throw new UnauthorizedException(AuthErrors.SOCIAL_EMAIL_NOT_VERIFIED);
    }

    const normalizedVerifiedEmail = profile.email?.trim().toLowerCase();

    // 1. Check if Account exists
    const account = await this.findAccountWithUser(
      dto.provider,
      providerAccountId,
    );

    if (account?.user?.deletedAt) {
      throw new UnauthorizedException(AuthErrors.INVALID_CREDENTIALS);
    }

    let user = account?.user || null;

    if (
      user &&
      !user.isEmailVerified &&
      normalizedVerifiedEmail &&
      emailVerified &&
      normalizedVerifiedEmail === (user.email ?? '').trim().toLowerCase()
    ) {
      await this.prisma.user.update({
        where: { id: user.id },
        data: { isEmailVerified: true },
      });
      user.isEmailVerified = true;
    }

    // 2. If no linked account, link by provider-verified email (NEVER untrusted client email)
    if (!user && normalizedVerifiedEmail) {
      user = await this.findAndLinkUserByVerifiedEmail(
        dto.provider,
        providerAccountId,
        normalizedVerifiedEmail,
      );
    }

    // 3. If still no user, auto-register
    const authenticatedUser =
      user ??
      (await this.autoRegisterSocialUser(
        dto,
        providerAccountId,
        normalizedVerifiedEmail,
        emailVerified,
        name,
      ));

    // 4. Shared ban / portal / driver eligibility validation
    this.authSession.assertAccountCanAuthenticate(authenticatedUser, {
      app: dto.app,
      context: 'Social login',
    });

    // 5. Issue session & unified auth payload
    const tokens = await this.authSession.createSession(
      authenticatedUser.id,
      authenticatedUser.role,
      authenticatedUser.isEmailVerified,
      meta,
    );
    return this.authSession.buildAuthResponse(tokens, authenticatedUser);
  }

  async linkSocialAccount(userId: string, dto: SocialLoginDto) {
    const profile = await this.verifySocialToken(dto.provider, dto.idToken);
    const providerAccountId = profile.sub;

    const existing = await this.prisma.account.findUnique({
      where: {
        provider_providerAccountId: {
          provider: dto.provider,
          providerAccountId,
        },
      },
      select: { userId: true },
    });

    if (existing) {
      if (existing.userId === userId) {
        return { message: CommonSuccess.OPERATION_SUCCESS };
      }
      throw new ConflictException(AuthErrors.SOCIAL_ACCOUNT_TAKEN);
    }

    const sameProvider = await this.prisma.account.findFirst({
      where: { userId, provider: dto.provider },
      select: { id: true },
    });
    if (sameProvider) {
      throw new ConflictException(AuthErrors.SOCIAL_PROVIDER_ALREADY_LINKED);
    }

    await this.prisma.account.create({
      data: { userId, provider: dto.provider, providerAccountId },
    });

    this.logger.log(`Linked ${dto.provider} account to user ${userId}`);
    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async unlinkSocialAccount(userId: string, provider: string) {
    if (provider !== 'GOOGLE' && provider !== 'APPLE') {
      throw new BadRequestException(AuthErrors.UNSUPPORTED_SOCIAL_PROVIDER);
    }

    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { password: true, email: true },
    });
    if (!user) throw new UnauthorizedException(AuthErrors.USER_NOT_FOUND);

    const account = await this.prisma.account.findFirst({
      where: { userId, provider },
      select: { id: true },
    });
    if (!account) {
      throw new NotFoundException(AuthErrors.SOCIAL_PROVIDER_NOT_LINKED);
    }

    const remaining = await this.prisma.account.count({ where: { userId } });

    // Invariant: never strip the user's last sign-in method unless they
    // have a usable fallback — password + email.
    if (remaining <= 1 && !(user.password && user.email)) {
      throw new BadRequestException(AuthErrors.CANNOT_UNLINK_LAST_METHOD);
    }

    await this.prisma.account.delete({ where: { id: account.id } });

    this.logger.log(`Unlinked ${provider} from user ${userId}`);
    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  private parseAudiences(envKey: string): string[] {
    return (this.config.get<string>(envKey)?.split(',') ?? [])
      .map((id) => id.trim())
      .filter(Boolean);
  }

  private async verifySocialToken(
    provider: string,
    idToken: string,
  ): Promise<VerifiedSocialProfile> {
    let profile: VerifiedSocialProfile;
    if (provider === 'GOOGLE') {
      profile = await this.verifyGoogleToken(idToken);
    } else if (provider === 'APPLE') {
      profile = await this.verifyAppleToken(idToken);
    } else {
      throw new BadRequestException(AuthErrors.UNSUPPORTED_SOCIAL_PROVIDER);
    }

    if (!profile.sub) {
      throw new BadRequestException(
        AuthErrors.SOCIAL_ACCOUNT_VERIFICATION_FAILED,
      );
    }
    return profile;
  }

  private findAccountWithUser(provider: string, providerAccountId: string) {
    return this.prisma.account.findUnique({
      where: {
        provider_providerAccountId: {
          provider,
          providerAccountId,
        },
      },
      include: {
        user: {
          include: AUTH_USER_INCLUDE,
        },
      },
    });
  }

  private async recoverOnUniqueAccountRace(
    error: unknown,
    provider: string,
    providerAccountId: string,
  ) {
    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === 'P2002'
    ) {
      const existingAccount = await this.findAccountWithUser(
        provider,
        providerAccountId,
      );
      if (existingAccount?.user && !existingAccount.user.deletedAt) {
        return existingAccount.user;
      }
    }
    throw error;
  }

  private async findAndLinkUserByVerifiedEmail(
    provider: string,
    providerAccountId: string,
    normalizedVerifiedEmail: string,
  ) {
    let user = await this.prisma.user.findFirst({
      where: {
        email: { equals: normalizedVerifiedEmail, mode: 'insensitive' },
      },
      include: AUTH_USER_INCLUDE,
    });

    if (!user) return null;

    const wasUnverified = !user.isEmailVerified;
    let recoveredFromRace = false;
    try {
      await this.prisma.$transaction(async (tx) => {
        await tx.account.create({
          data: {
            userId: user!.id,
            provider,
            providerAccountId,
          },
        });

        if (wasUnverified) {
          // Prevent pre-account hijacking: someone who registered this email before
          // verifying it must not retain password or session access after OAuth verification.
          await tx.user.update({
            where: { id: user!.id },
            data: { isEmailVerified: true, password: null },
          });
          await tx.session.deleteMany({ where: { userId: user!.id } });
        }
      });
    } catch (error) {
      recoveredFromRace = true;
      user = await this.recoverOnUniqueAccountRace(
        error,
        provider,
        providerAccountId,
      );
    }

    if (wasUnverified && !recoveredFromRace) {
      user.isEmailVerified = true;
      user.password = null;
      await this.revocation.invalidateUserRedisAndSockets(user.id);
    }

    this.logger.log(
      `Linked ${provider} account to existing user ${user.email}`,
    );
    return user;
  }

  private async createAutoRegisteredUser(
    dto: SocialLoginDto,
    providerAccountId: string,
    normalizedVerifiedEmail: string | undefined,
    emailVerified: boolean,
    name: string | undefined,
  ) {
    return this.prisma.$transaction(async (tx) => {
      const u = await tx.user.create({
        data: {
          email: normalizedVerifiedEmail ?? null,
          name: name ?? 'New User',
          role: dto.app === 'driver' ? Role.DRIVER : Role.CUSTOMER,
          language: Language.AR,
          isEmailVerified: Boolean(normalizedVerifiedEmail && emailVerified),
          accounts: {
            create: {
              provider: dto.provider,
              providerAccountId,
            },
          },
        },
      });

      if (dto.app === 'driver') {
        await tx.driver.create({
          data: {
            userId: u.id,
            name: u.name,
            vehicleType: 'MOTORCYCLE',
            isApproved: false,
          },
        });
      }

      if (dto.app === 'customer') {
        await tx.customer.create({ data: { userId: u.id } });
      }

      return tx.user.findUniqueOrThrow({
        where: { id: u.id },
        include: AUTH_USER_INCLUDE,
      });
    });
  }

  private async autoRegisterSocialUser(
    dto: SocialLoginDto,
    providerAccountId: string,
    normalizedVerifiedEmail: string | undefined,
    emailVerified: boolean,
    name: string | undefined,
  ) {
    if (dto.app === 'vendor') {
      throw new ForbiddenException(AuthErrors.ONLY_VENDOR_APP_ALLOWED);
    }

    let resolvedUser: Awaited<ReturnType<typeof this.createAutoRegisteredUser>>;
    try {
      resolvedUser = await this.createAutoRegisteredUser(
        dto,
        providerAccountId,
        normalizedVerifiedEmail,
        emailVerified,
        name,
      );
    } catch (error) {
      resolvedUser = await this.recoverOnUniqueAccountRace(
        error,
        dto.provider,
        providerAccountId,
      );
    }

    this.logger.log(
      `Auto-registered new user via ${dto.provider}: ${resolvedUser.email}`,
    );
    return resolvedUser;
  }
}
