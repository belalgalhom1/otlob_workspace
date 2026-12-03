import { ExtractJwt, Strategy } from 'passport-jwt';
import { PassportStrategy } from '@nestjs/passport';
import { Injectable, Optional, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Permission, Role } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../../infrastructure/redis/redis.service';
import { JwtAccessPayload } from '../../../common/interfaces/jwt-payload.interface';
import {
  AuthErrors,
  CommonErrors,
} from '../../../common/constants/response.constants';
import { isUserTokenRevoked } from '../../../common/utils/token-revocation.util';

@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy, 'jwt') {
  constructor(
    config: ConfigService,
    private redis: RedisService,
    @Optional() private prisma?: PrismaService,
  ) {
    super({
      jwtFromRequest: ExtractJwt.fromAuthHeaderAsBearerToken(),
      ignoreExpiration: false,
      secretOrKey: config.getOrThrow<string>('JWT_ACCESS_SECRET'),
    });
  }

  private readStrict(key: string): Promise<string | null> {
    const strictFn = (
      this.redis as unknown as { getStrict?: (k: string) => Promise<string | null> }
    ).getStrict;
    return typeof strictFn === 'function'
      ? strictFn.call(this.redis, key)
      : this.redis.get(key);
  }

  async validate(payload: JwtAccessPayload): Promise<JwtAccessPayload> {
    if (!payload?.sub || !payload?.sid) {
      throw new UnauthorizedException(AuthErrors.USER_NOT_FOUND);
    }

    let resolvedPermissions: Permission[] | undefined = payload.permissions;

    try {
      // Fast sub-millisecond RAM check in Redis for banned users or revoked sessions
      const [isBanned, isRevokedSession, revokedUserMarker] = await Promise.all(
        [
          this.readStrict(`banned:user:${payload.sub}`),
          this.readStrict(`revoked:session:${payload.sid}`),
          this.readStrict(`revoked:user:${payload.sub}`),
        ],
      );

      if (isBanned) {
        throw new UnauthorizedException(AuthErrors.BANNED);
      }

      if (isRevokedSession || isUserTokenRevoked(revokedUserMarker, payload)) {
        throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
      }
    } catch (error) {
      if (error instanceof UnauthorizedException) {
        throw error;
      }

      // Fail-closed fallback: when Redis is unreachable, consult PostgreSQL
      // directly for ban/deletion state and active session existence.
      if (!this.prisma) {
        throw new UnauthorizedException(CommonErrors.UNAUTHORIZED);
      }

      const [dbUser, dbSession] = await Promise.all([
        this.prisma.user.findUnique({
          where: { id: payload.sub },
          select: { isBanned: true, deletedAt: true, permissions: true },
        }),
        this.prisma.session.findUnique({
          where: { id: payload.sid },
          select: { expiresAt: true },
        }),
      ]);

      if (!dbUser || dbUser.deletedAt != null) {
        throw new UnauthorizedException(AuthErrors.USER_NOT_FOUND);
      }
      if (dbUser.isBanned) {
        throw new UnauthorizedException(AuthErrors.BANNED);
      }
      if (!dbSession || dbSession.expiresAt <= new Date()) {
        throw new UnauthorizedException(AuthErrors.SESSION_EXPIRED);
      }
      resolvedPermissions = dbUser.permissions ?? [];
    }

    if (
      payload.role === Role.ADMIN &&
      resolvedPermissions === undefined &&
      this.prisma
    ) {
      const adminRow = await this.prisma.user.findUnique({
        where: { id: payload.sub },
        select: { permissions: true },
      });
      resolvedPermissions = adminRow?.permissions ?? [];
    }

    return {
      sub: payload.sub,
      sid: payload.sid,
      role: payload.role,
      verified: payload.verified,
      ...(resolvedPermissions !== undefined
        ? { permissions: resolvedPermissions }
        : {}),
      ...(typeof payload.iat === 'number' ? { iat: payload.iat } : {}),
      ...(typeof payload.iatMs === 'number' ? { iatMs: payload.iatMs } : {}),
    };
  }
}
