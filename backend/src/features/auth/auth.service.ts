import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { JwtService } from '@nestjs/jwt';
import { Language, Prisma, Role, VendorMemberRole } from '@prisma/client';
import * as bcrypt from 'bcrypt';
import {
  JWT_ACCESS_SERVICE,
  JWT_REFRESH_SERVICE,
} from 'src/common/constants/jwt.constants';
import {
  AuthErrors,
  CommonSuccess,
  UserErrors,
  ValidationErrors,
  VendorErrors,
} from 'src/common/constants/response.constants';
import { OtpRequestedEvent } from 'src/common/events';
import { EVENTS } from 'src/common/events/event-names';
import { JwtRefreshPayload } from 'src/common/interfaces/jwt-payload.interface';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { DriverTrackingService } from '../location/driver-tracking.service';
import { OtpService } from '../otp/otp.service';
import { AuthSessionService } from './auth-session.service';
import {
  CompleteVendorMemberActivationDto,
  ForgotPasswordDto,
  LoginDto,
  LogoutDto,
  RegisterDto,
  RequestVendorMemberActivationDto,
  ResetPasswordDto,
  SendOtpDto,
  SocialLoginDto,
  VerifyOtpDto,
} from './dto/auth.dto';
import { SessionRevocationService } from './session-revocation.service';
import { SocialAuthService } from './social-auth.service';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly sessionRevocation: SessionRevocationService;
  private readonly authSession: AuthSessionService;
  private readonly socialAuth: SocialAuthService;

  constructor(
    private prisma: PrismaService,
    @Inject(JWT_ACCESS_SERVICE) accessJwt: JwtService,
    @Inject(JWT_REFRESH_SERVICE) refreshJwt: JwtService,
    private otpService: OtpService,
    private eventEmitter: EventEmitter2,
    config: ConfigService,
    socketService: SocketService,
    redis: RedisService,
    driverTracking: DriverTrackingService,
    @Optional() sessionRevocation?: SessionRevocationService,
    @Optional() authSession?: AuthSessionService,
    @Optional() socialAuth?: SocialAuthService,
  ) {
    this.sessionRevocation =
      sessionRevocation ??
      new SessionRevocationService(prisma, redis, socketService, config);
    this.authSession =
      authSession ??
      new AuthSessionService(
        prisma,
        accessJwt,
        refreshJwt,
        config,
        redis,
        eventEmitter,
        driverTracking,
        socketService,
        this.sessionRevocation,
      );
    this.socialAuth =
      socialAuth ??
      new SocialAuthService(
        prisma,
        config,
        this.authSession,
        redis,
        socketService,
        this.sessionRevocation,
      );
  }

  private createRegisteredUser(
    dto: RegisterDto,
    normalizedEmail: string,
    normalizedPhone: string | null,
    hashedPassword: string,
    isAdminCreated: boolean,
  ) {
    return this.prisma.$transaction(
      async (tx) => {
        const existing = await tx.user.findFirst({
          where: {
            email: { equals: normalizedEmail, mode: 'insensitive' },
          },
          select: { id: true },
        });

        if (existing) {
          throw new ConflictException(AuthErrors.USER_EXISTS);
        }

        if (normalizedPhone) {
          const existingPhone = await tx.user.findFirst({
            where: { phone: normalizedPhone },
          });
          if (existingPhone) {
            throw new ConflictException(UserErrors.PHONE_ALREADY_EXISTS);
          }
        }

        const effectiveRole = dto.role ?? Role.CUSTOMER;
        const u = await tx.user.create({
          data: {
            email: normalizedEmail,
            phone: normalizedPhone,
            password: hashedPassword,
            name: dto.name,
            role: effectiveRole,
            language: Language.AR,
            isEmailVerified: isAdminCreated,
            isPhoneVerified: isAdminCreated ? Boolean(normalizedPhone) : false,
          },
        });

        if (
          effectiveRole === Role.CUSTOMER &&
          typeof tx.customer?.create === 'function'
        ) {
          await tx.customer.create({
            data: { userId: u.id },
          });
        }

        if (dto.role === Role.DRIVER_MANAGER) {
          await tx.driverManager.create({
            data: { userId: u.id },
          });
        }

        if (isAdminCreated && dto.role === Role.VENDOR_MEMBER && dto.vendorId) {
          const vendor = await tx.vendor.findFirst({
            where: { id: dto.vendorId, deletedAt: null },
            select: { id: true },
          });
          if (!vendor) {
            throw new NotFoundException(VendorErrors.NOT_FOUND);
          }
          await tx.vendorMember.create({
            data: {
              userId: u.id,
              vendorId: dto.vendorId,
              role:
                (dto.vendorRole as VendorMemberRole) ?? VendorMemberRole.STAFF,
            },
          });
        }

        return u;
      },
      { isolationLevel: Prisma.TransactionIsolationLevel.Serializable },
    );
  }

  async register(
    dto: RegisterDto,
    isAdminCreated: boolean = false,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    const normalizedEmail = dto.email.trim().toLowerCase();
    const normalizedPhone = dto.phone?.trim() || null;
    const hashedPassword = await bcrypt.hash(dto.password, 10);

    let user: Awaited<ReturnType<typeof this.createRegisteredUser>>;
    try {
      user = await this.createRegisteredUser(
        dto,
        normalizedEmail,
        normalizedPhone,
        hashedPassword,
        isAdminCreated,
      );
    } catch (error) {
      // Race backstop: convert P2002/P2034 from concurrent registrations into 409.
      if (
        error instanceof Prisma.PrismaClientKnownRequestError &&
        (error.code === 'P2002' || error.code === 'P2034')
      ) {
        const uniqueTarget = String(
          (error.meta as { target?: string | string[] } | undefined)?.target ??
            '',
        );
        if (error.code === 'P2002' && uniqueTarget.includes('phone')) {
          throw new ConflictException(UserErrors.PHONE_ALREADY_EXISTS);
        }
        throw new ConflictException(AuthErrors.USER_EXISTS);
      }
      throw error;
    }

    if (user.email && !isAdminCreated) {
      try {
        await this.requestVerification({
          contact: user.email,
          method: 'EMAIL',
        });
      } catch (err) {
        this.logger.warn(
          `Post-registration verification OTP dispatch failed for ${user.email}: ${err instanceof Error ? err.message : String(err)}`,
        );
      }
    }

    const tokens = await this.authSession.createSession(
      user.id,
      user.role,
      user.isEmailVerified,
      meta,
    );
    return this.authSession.buildAuthResponse(tokens, user);
  }

  async login(
    dto: LoginDto,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    const email = dto.email.trim().toLowerCase();
    this.logger.log(`Login attempt for: ${email}`);
    const user = await this.prisma.user.findFirst({
      where: { email: { equals: email, mode: 'insensitive' } },
      include: {
        vendorMemberships: {
          include: {
            vendor: true,
          },
        },
        driver: {
          select: {
            isApproved: true,
            status: true,
            avatar: true,
          },
        },
      },
    });

    if (!user) {
      this.logger.warn(`Login failed: User not found for ${dto.email}`);
      throw new UnauthorizedException(AuthErrors.INVALID_CREDENTIALS);
    }

    if (user.isBanned) {
      this.logger.warn(`Login failed: User is banned: ${dto.email}`);
      throw new UnauthorizedException(AuthErrors.BANNED);
    }

    if (!user.password) {
      if (!user.isEmailVerified) {
        this.logger.warn(
          `Login failed: Invited account not yet verified for ${dto.email}`,
        );
        throw new ForbiddenException(AuthErrors.UNVERIFIED);
      }
      this.logger.warn(
        `Login failed: OAuth account without password for ${dto.email}`,
      );
      throw new UnauthorizedException(AuthErrors.SOCIAL_LOGIN_REQUIRED);
    }

    const isMatch = await bcrypt.compare(dto.password, user.password);
    if (!isMatch) {
      this.logger.warn(`Login failed: Password mismatch for ${dto.email}`);
      throw new UnauthorizedException(AuthErrors.INVALID_CREDENTIALS);
    }

    if (!user.isEmailVerified) {
      this.logger.warn(`Login failed: Email not verified: ${dto.email}`);
      throw new ForbiddenException(AuthErrors.UNVERIFIED);
    }

    this.authSession.assertAccountCanAuthenticate(user, {
      app: dto.app,
      context: 'Login',
    });

    this.logger.log(`Login success: ${dto.email}`);
    const tokens = await this.authSession.createSession(
      user.id,
      user.role,
      true,
      meta,
    );
    return this.authSession.buildAuthResponse(tokens, user);
  }

  socialLogin(
    dto: SocialLoginDto,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    return this.socialAuth.socialLogin(dto, meta);
  }

  linkSocialAccount(userId: string, dto: SocialLoginDto) {
    return this.socialAuth.linkSocialAccount(userId, dto);
  }

  unlinkSocialAccount(userId: string, provider: string) {
    return this.socialAuth.unlinkSocialAccount(userId, provider);
  }

  async requestVerification(dto: SendOtpDto) {
    if (dto.method === 'SMS') {
      throw new BadRequestException(ValidationErrors.METHOD_INVALID);
    }

    const contact = this.normalizeContact(dto.contact);
    const user = await this.findUserByEmailOrPhone(contact);
    const canonicalContact = user
      ? contact.includes('@')
        ? (user.email?.trim().toLowerCase() ?? contact)
        : (user.phone?.trim() ?? contact)
      : contact;

    await this.dispatchOtpForAccount(
      contact,
      canonicalContact,
      dto.method,
      'VERIFICATION',
      Boolean(user),
    );

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async verifyContact(dto: VerifyOtpDto) {
    const isPasswordReset = dto.purpose === 'PASSWORD_RESET';
    const contact = this.normalizeContact(dto.contact);
    const cleanCode = dto.code.trim();

    const isValid = isPasswordReset
      ? await this.otpService.peekOtp(contact, cleanCode, 'PASSWORD_RESET')
      : await this.otpService.validateOtp(contact, cleanCode, 'VERIFICATION');

    if (!isValid) throw new BadRequestException(AuthErrors.OTP_INVALID);

    if (!isPasswordReset) {
      const isEmail = contact.includes('@');
      await this.prisma.user.updateMany({
        where: isEmail
          ? { email: { equals: contact, mode: 'insensitive' } }
          : { phone: contact },
        data: {
          isEmailVerified: isEmail ? true : undefined,
          isPhoneVerified: !isEmail ? true : undefined,
        },
      });
    }

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async requestVendorMemberActivation(dto: RequestVendorMemberActivationDto) {
    const normalizedEmail = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findFirst({
      where: {
        email: { equals: normalizedEmail, mode: 'insensitive' },
        deletedAt: null,
      },
      include: {
        vendorMemberships: {
          select: { id: true },
        },
      },
    });

    this.assertInvitedVendorMemberEligible(user);

    const code = await this.otpService.generateOtp(
      normalizedEmail,
      'VERIFICATION',
    );

    this.eventEmitter.emit(
      EVENTS.AUTH_OTP_REQUESTED,
      new OtpRequestedEvent(normalizedEmail, code, 'EMAIL', 'VERIFICATION'),
    );

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async completeVendorMemberActivation(
    dto: CompleteVendorMemberActivationDto,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    const normalizedEmail = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findFirst({
      where: {
        email: { equals: normalizedEmail, mode: 'insensitive' },
        deletedAt: null,
      },
      include: {
        vendorMemberships: {
          include: {
            vendor: true,
          },
        },
      },
    });

    this.assertInvitedVendorMemberEligible(user);

    const isValid = await this.otpService.validateOtp(
      normalizedEmail,
      dto.code.trim(),
      'VERIFICATION',
    );
    if (!isValid) {
      throw new BadRequestException(AuthErrors.OTP_INVALID);
    }

    const hashedPassword = await bcrypt.hash(dto.password, 10);
    const updatedUser = await this.prisma.user.update({
      where: { id: user.id },
      data: {
        name: dto.name.trim(),
        password: hashedPassword,
        isEmailVerified: true,
      },
      include: {
        vendorMemberships: {
          include: {
            vendor: true,
          },
        },
      },
    });

    const tokens = await this.authSession.createSession(
      updatedUser.id,
      updatedUser.role,
      true,
      meta,
    );
    this.logger.log(`Vendor member account activated: ${normalizedEmail}`);

    return this.authSession.buildAuthResponse(tokens, updatedUser);
  }

  async forgotPassword(dto: ForgotPasswordDto) {
    const contact = this.normalizeContact(dto.contact);
    if (!contact.includes('@')) {
      throw new BadRequestException(ValidationErrors.METHOD_INVALID);
    }

    const user = await this.findUserByEmailOrPhone(contact);
    const canonicalContact = user
      ? (user.email?.trim().toLowerCase() ?? contact)
      : contact;

    await this.dispatchOtpForAccount(
      contact,
      canonicalContact,
      'EMAIL',
      'PASSWORD_RESET',
      Boolean(user),
    );

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async resetPassword(dto: ResetPasswordDto) {
    const contact = this.normalizeContact(dto.contact);
    const isValid = await this.otpService.validateOtp(
      contact,
      dto.code.trim(),
      'PASSWORD_RESET',
    );
    if (!isValid) throw new BadRequestException(AuthErrors.OTP_INVALID);

    const existingUser = await this.findUserByEmailOrPhone(contact);
    if (!existingUser) throw new NotFoundException(UserErrors.USER_NOT_FOUND);

    const hashedPassword = await bcrypt.hash(dto.newPassword, 10);

    const user = await this.prisma.user.update({
      where: { id: existingUser.id },
      data: { password: hashedPassword },
      select: { id: true },
    });

    await this.sessionRevocation.revokeUserSessions(user.id);

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  refreshTokens(
    payload: JwtRefreshPayload,
    rawRefreshToken: string,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    return this.authSession.refreshTokens(payload, rawRefreshToken, meta);
  }

  logout(userId: string, sessionId: string, dto?: LogoutDto) {
    return this.authSession.logout(userId, sessionId, dto);
  }

  logoutAll(userId: string) {
    return this.authSession.logoutAll(userId);
  }

  private normalizeContact(rawContact: string): string {
    const trimmed = rawContact.trim();
    return trimmed.includes('@') ? trimmed.toLowerCase() : trimmed;
  }

  private findUserByEmailOrPhone(contact: string) {
    return this.prisma.user.findFirst({
      where: {
        OR: [
          { email: { equals: contact, mode: 'insensitive' } },
          { phone: contact },
        ],
      },
    });
  }

  private async dispatchOtpForAccount(
    rawContact: string,
    canonicalContact: string,
    method: 'EMAIL' | 'SMS',
    purpose: 'VERIFICATION' | 'PASSWORD_RESET',
    userExists: boolean,
  ): Promise<void> {
    if (!userExists) {
      // Rate-limit uniformly even when unregistered to prevent account enumeration.
      if (typeof this.otpService.enforceGenerationRateLimit === 'function') {
        await this.otpService.enforceGenerationRateLimit(rawContact, purpose);
      }
      return;
    }

    const code = await this.otpService.generateOtp(canonicalContact, purpose);
    this.eventEmitter.emit(
      EVENTS.AUTH_OTP_REQUESTED,
      new OtpRequestedEvent(canonicalContact, code, method, purpose),
    );
  }

  private assertInvitedVendorMemberEligible(
    user: {
      role: Role;
      isBanned: boolean;
      isEmailVerified: boolean;
      password: string | null;
      vendorMemberships: unknown[];
    } | null,
  ): asserts user is NonNullable<typeof user> {
    if (
      !user ||
      user.role !== Role.VENDOR_MEMBER ||
      user.vendorMemberships.length === 0
    ) {
      throw new NotFoundException(AuthErrors.VENDOR_INVITE_NOT_FOUND);
    }

    if (user.isBanned) {
      throw new UnauthorizedException(AuthErrors.BANNED);
    }

    if (user.isEmailVerified && user.password) {
      throw new ConflictException(AuthErrors.VENDOR_ACCOUNT_ALREADY_ACTIVE);
    }
  }
}
