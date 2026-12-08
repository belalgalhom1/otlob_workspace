import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  Logger,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { DriverStatus, Role } from '@prisma/client';
import * as crypto from 'crypto';
import { randomUUID } from 'crypto';
import {
  JWT_ACCESS_SERVICE,
  JWT_REFRESH_SERVICE,
} from '../../common/constants/jwt.constants';
import {
  AuthErrors,
  CommonSuccess,
  DriverErrors,
} from '../../common/constants/response.constants';
import { DriverStatusChangedEvent } from '../../common/events';
import { EVENTS } from '../../common/events/event-names';
import {
  JwtAccessPayload,
  JwtRefreshPayload,
} from '../../common/interfaces/jwt-payload.interface';
import { parseDurationMs } from '../../common/utils/token-revocation.util';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import { DriverTrackingService } from '../location/driver-tracking.service';
import { LogoutDto } from './dto/auth.dto';
import { SessionRevocationService } from './session-revocation.service';

// In-flight deduplication window (in seconds) to safely absorb simultaneous
// concurrent refresh calls from the same client without re-rotating or desyncing.
const REFRESH_INFLIGHT_TTL_SECONDS = 5;

const VENDOR_PORTAL_ROLES = new Set<Role>([
  Role.VENDOR_MEMBER,
  Role.ADMIN,
  Role.SUPER_ADMIN,
  Role.DRIVER_MANAGER,
]);

export interface DriverAuthSnapshot {
  isApproved: boolean;
  status: DriverStatus;
  avatar?: string | null;
}

export interface AuthAccountSnapshot {
  id: string;
  email?: string | null;
  role: Role;
  isBanned: boolean;
  driver?: DriverAuthSnapshot | null;
}

@Injectable()
export class AuthSessionService {
  private readonly logger = new Logger(AuthSessionService.name);
  private readonly revocation: SessionRevocationService;

  constructor(
    private readonly prisma: PrismaService,
    @Inject(JWT_ACCESS_SERVICE) private readonly accessJwt: JwtService,
    @Inject(JWT_REFRESH_SERVICE) private readonly refreshJwt: JwtService,
    private readonly config: ConfigService,
    private readonly redis: RedisService,
    private readonly eventEmitter: EventEmitter2,
    private readonly driverTracking: DriverTrackingService,
    @Optional() socketService?: SocketService,
    @Optional() sessionRevocation?: SessionRevocationService,
  ) {
    this.revocation =
      sessionRevocation ??
      new SessionRevocationService(prisma, redis, socketService, config);
  }

  /**
   * Shared gate enforcing ban status, app portal eligibility, and driver
   * approval/suspension status consistently across login, socialLogin, and refresh.
   */
  assertAccountCanAuthenticate(
    user: AuthAccountSnapshot,
    options?: {
      app?: string;
      driverProfile?: DriverAuthSnapshot | null;
      context?: string;
    },
  ): void {
    const contextLabel = options?.context ?? 'Auth';

    if (user.isBanned) {
      this.logger.warn(
        `${contextLabel} failed: User is banned (${user.email ?? user.id})`,
      );
      throw new UnauthorizedException(AuthErrors.BANNED);
    }

    if (options?.app === 'driver' && user.role !== Role.DRIVER) {
      this.logger.warn(
        `${contextLabel} failed: Invalid app access for user ${user.email ?? user.id}`,
      );
      throw new ForbiddenException(AuthErrors.ONLY_DRIVERS_APP_ALLOWED);
    }

    if (options?.app === 'vendor' && !VENDOR_PORTAL_ROLES.has(user.role)) {
      this.logger.warn(
        `${contextLabel} failed: Non-vendor/admin user ${user.email ?? user.id} attempted Vendor app`,
      );
      throw new ForbiddenException(AuthErrors.ONLY_VENDOR_APP_ALLOWED);
    }

    if (options?.app === 'customer' && user.role === Role.DRIVER) {
      throw new ForbiddenException(AuthErrors.ONLY_DRIVERS_APP_ALLOWED);
    }

    if (user.role === Role.DRIVER) {
      const driver = options?.driverProfile ?? user.driver;
      if (!driver || !driver.isApproved) {
        this.logger.warn(
          `${contextLabel} failed: Driver pending approval (${user.email ?? user.id})`,
        );
        throw new ForbiddenException(DriverErrors.NOT_APPROVED);
      }
      // Deliberately allow DriverStatus.SUSPENDED through auth/refresh:
      // the Driver App routes suspended drivers to SuspendedScreen (/suspended)
      // to settle commission debt, while driving/shift/dispatch/WS layers
      // enforce ACCOUNT_SUSPENDED.
    }
  }

  buildAuthResponse<
    T extends {
      avatar?: string | null;
      password?: string | null;
      driver?: { avatar?: string | null } | null;
    },
  >(
    tokens: { access_token: string; refresh_token: string },
    user: T,
    driverAvatarOverride?: string | null,
  ) {
    const userWithoutPassword: Omit<T, 'password'> & {
      password?: string | null;
    } = {
      ...user,
    };
    delete userWithoutPassword.password;
    const coalescedAvatar =
      userWithoutPassword.avatar ??
      driverAvatarOverride ??
      userWithoutPassword.driver?.avatar ??
      null;
    return {
      ...tokens,
      user: { ...userWithoutPassword, avatar: coalescedAvatar },
    };
  }

  async createSession(
    userId: string,
    role: string,
    verified: boolean,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    const refreshExpiresIn = this.config.getOrThrow<string>(
      'JWT_REFRESH_EXPIRATION',
    );
    const expiresAt = this.parseExpiry(refreshExpiresIn);
    const sessionId = randomUUID();
    const iatMs = await this.revocation.resolveFreshAccessIssuedAtMs(userId);

    const { access_token, refresh_token } = await this.signTokenPair(
      userId,
      sessionId,
      role as Role,
      verified,
      iatMs,
    );

    const hashedRt = this.hashRefreshToken(refresh_token);

    await this.prisma.session.create({
      data: {
        id: sessionId,
        userId,
        hashedRt,
        expiresAt,
        ipAddress: meta?.ipAddress,
        userAgent: meta?.userAgent,
      },
    });

    return { access_token, refresh_token };
  }

  async refreshTokens(
    payload: JwtRefreshPayload,
    rawRefreshToken: string,
    meta?: { ipAddress?: string; userAgent?: string },
  ) {
    const session = await this.prisma.session.findUnique({
      where: { id: payload.sid },
      include: {
        user: {
          select: {
            id: true,
            role: true,
            name: true,
            avatar: true,
            isBanned: true,
            banReason: true,
            isEmailVerified: true,
            deletedAt: true,
            permissions: true,
            vendorMemberships: {
              include: {
                vendor: true,
              },
            },
          },
        },
      },
    });

    if (!session || session.userId !== payload.sub) {
      throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
    }

    if (session.expiresAt < new Date()) {
      // Opportunistically purge every expired session for this user instead of
      // only the current one, so stale rows don't accumulate until the cron.
      await this.prisma.session.deleteMany({
        where: { userId: payload.sub, expiresAt: { lt: new Date() } },
      });
      throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
    }

    const driverProfile = await this.prisma.driver.findUnique({
      where: { userId: payload.sub },
      select: { isApproved: true, status: true, avatar: true },
    });

    const user = session.user;

    if (user.deletedAt) {
      await this.prisma.session.deleteMany({ where: { userId: payload.sub } });
      throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
    }

    this.assertAccountCanAuthenticate(user, {
      driverProfile,
      context: 'Token refresh',
    });

    const incomingHash = this.hashRefreshToken(rawRefreshToken);

    const isMatch =
      incomingHash.length === session.hashedRt.length &&
      crypto.timingSafeEqual(
        Buffer.from(incomingHash),
        Buffer.from(session.hashedRt),
      );

    const inflightKey = `auth:inflight:${session.id}:${incomingHash}`;

    if (!isMatch) {
      const cached = await this.getInflightCachedRotation(inflightKey);
      if (cached) {
        return cached;
      }
      throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
    }

    const refreshExpiresIn = this.config.getOrThrow<string>(
      'JWT_REFRESH_EXPIRATION',
    );
    const expiresAt = this.parseExpiry(refreshExpiresIn);
    const iatMs = await this.revocation.resolveFreshAccessIssuedAtMs(user.id);

    const tokens = await this.signTokenPair(
      user.id,
      session.id,
      user.role,
      user.isEmailVerified,
      iatMs,
    );

    const newHashedRt = this.hashRefreshToken(tokens.refresh_token);

    // Optimistic concurrency update: only rotate if hashedRt still matches incomingHash.
    const updateResult = await this.prisma.session.updateMany({
      where: {
        id: session.id,
        hashedRt: session.hashedRt,
      },
      data: {
        hashedRt: newHashedRt,
        expiresAt,
        ipAddress: meta?.ipAddress ?? session.ipAddress,
        userAgent: meta?.userAgent ?? session.userAgent,
      },
    });

    const responsePayload = this.buildAuthResponse(
      tokens,
      user,
      driverProfile?.avatar ?? null,
    );

    if (updateResult.count === 0) {
      const cached = await this.getInflightCachedRotation(inflightKey);
      if (cached) {
        return cached;
      }
      throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
    }

    // Cache the rotation response briefly for simultaneous requests only.
    // Never fail an already-committed DB token rotation on a transient Redis blip.
    try {
      await this.redis.set(
        inflightKey,
        JSON.stringify(responsePayload),
        REFRESH_INFLIGHT_TTL_SECONDS,
      );
    } catch (err) {
      this.logger.warn(
        `Failed to cache in-flight token rotation for session ${session.id}: ${err instanceof Error ? err.message : String(err)}`,
      );
    }

    return responsePayload;
  }

  async logout(userId: string, sessionId: string, dto?: LogoutDto) {
    await this.assertDriverReadyForLogoutAndGoOffline(userId);

    await this.revocation.revokeSessions([sessionId], {
      deleteDb: true,
      userId,
    });

    if (dto?.fcmToken) {
      await this.prisma.device.deleteMany({
        where: { userId, token: dto.fcmToken },
      });
    }

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  async logoutAll(userId: string) {
    await this.assertDriverReadyForLogoutAndGoOffline(userId);

    await this.prisma.device.deleteMany({ where: { userId } });
    await this.revocation.revokeUserSessions(userId);

    return { message: CommonSuccess.OPERATION_SUCCESS };
  }

  private async signTokenPair(
    userId: string,
    sessionId: string,
    role: Role,
    verified: boolean,
    iatMs: number,
  ) {
    const accessPayload: JwtAccessPayload = {
      sub: userId,
      sid: sessionId,
      role,
      verified,
      iatMs,
    };

    const refreshPayload: JwtRefreshPayload = {
      sub: userId,
      sid: sessionId,
    };

    const [access_token, refresh_token] = await Promise.all([
      this.accessJwt.signAsync(accessPayload),
      this.refreshJwt.signAsync(refreshPayload),
    ]);

    return { access_token, refresh_token };
  }

  private hashRefreshToken(token: string): string {
    return crypto.createHash('sha256').update(token).digest('hex');
  }

  private parseExpiry(expiry: string): Date {
    return new Date(
      Date.now() + parseDurationMs(expiry, 7 * 24 * 60 * 60 * 1000),
    );
  }

  private async getInflightCachedRotation(
    key: string,
    retries = 2,
    delayMs = 60,
  ): Promise<Record<string, unknown> | null> {
    for (let i = 0; i <= retries; i++) {
      try {
        const cached = await this.redis.get(key);
        if (cached) {
          try {
            return JSON.parse(cached) as Record<string, unknown>;
          } catch {
            return null;
          }
        }
      } catch {
        // Retry briefly while transient Redis reads settle.
      }
      if (i < retries) {
        await new Promise((resolve) => setTimeout(resolve, delayMs));
      }
    }
    return null;
  }

  private async assertDriverReadyForLogoutAndGoOffline(
    userId: string,
  ): Promise<void> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        role: true,
        driver: {
          select: {
            id: true,
            status: true,
            primaryGroups: {
              where: { status: { notIn: ['CANCELLED', 'DELIVERED'] } },
              select: { id: true },
            },
            assistGroups: {
              where: { status: { notIn: ['CANCELLED', 'DELIVERED'] } },
              select: { id: true },
            },
          },
        },
      },
    });

    if (user?.role === Role.DRIVER && user.driver) {
      if (
        (user.driver.primaryGroups?.length ?? 0) > 0 ||
        (user.driver.assistGroups?.length ?? 0) > 0
      ) {
        throw new BadRequestException(AuthErrors.CANNOT_LOGOUT_ON_DELIVERY);
      }

      await this.setDriverOfflineAfterLogoutIfNoActiveShift(
        user.driver.id,
        userId,
        user.driver.status,
      );
    }
  }

  private async setDriverOfflineAfterLogoutIfNoActiveShift(
    driverId: string,
    userId: string,
    currentStatus: DriverStatus,
  ) {
    const activeShift = await this.prisma.driverShift.findFirst({
      where: { driverId, status: 'ACTIVE' },
      select: { id: true },
    });

    // Logout ends the app session, not the driver's scheduled work shift.
    if (activeShift) return;

    await this.prisma.driver.update({
      where: { id: driverId },
      data: { status: DriverStatus.OFFLINE },
    });
    await this.driverTracking.removeDriverLocation(driverId);
    this.eventEmitter.emit(
      EVENTS.DRIVER_STATUS_CHANGED,
      new DriverStatusChangedEvent(
        driverId,
        userId,
        currentStatus,
        DriverStatus.OFFLINE,
      ),
    );
  }
}
