import { Injectable, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { SocketService } from '../../infrastructure/socket/socket.service';
import {
  computeFreshTokenIssuedAtMs,
  createUserRevocationMarker,
  resolveAccessExpirySeconds,
} from '../../common/utils/token-revocation.util';

export interface RevokeUserSessionsOptions {
  /** Whether to delete matching `Session` rows in PostgreSQL. Defaults to `true`. */
  deleteDb?: boolean;
  /** Optional ban reason string; when set, writes `banned:user:<userId>` (30d TTL). */
  banReason?: string;
}

export interface RevokeSessionsOptions {
  /** Whether to delete matching `Session` rows in PostgreSQL. Defaults to `false`. */
  deleteDb?: boolean;
  /** Optional `userId` filter when deleting DB sessions alongside Redis revocation. */
  userId?: string;
}

@Injectable()
export class SessionRevocationService {
  constructor(
    @Optional() private readonly prisma?: PrismaService,
    @Optional() private readonly redis?: RedisService,
    @Optional() private readonly socketService?: SocketService,
    @Optional() private readonly config?: ConfigService,
  ) {}

  getAccessExpirySeconds(): number {
    return resolveAccessExpirySeconds(
      this.config?.get<string>('JWT_ACCESS_EXPIRATION'),
    );
  }

  /**
   * Computes a strict `iatMs` strictly newer than any active `revoked:user:<id>`
   * marker, lazily migrating legacy `"1"` markers so newly issued sessions pass
   * validation immediately while older tokens stay rejected.
   */
  async resolveFreshAccessIssuedAtMs(userId: string): Promise<number> {
    const key = `revoked:user:${userId}`;
    let revokedMarker: string | null = null;
    if (typeof this.redis?.get === 'function') {
      try {
        revokedMarker = await this.redis.get(key);
      } catch {
        revokedMarker = null;
      }
    }

    const { iatMs, migratedMarker } =
      computeFreshTokenIssuedAtMs(revokedMarker);
    if (migratedMarker && typeof this.redis?.set === 'function') {
      try {
        await this.redis.set(
          key,
          migratedMarker,
          this.getAccessExpirySeconds(),
        );
      } catch {
        // Non-fatal: newly issued token remains safe on next refresh.
      }
    }
    return iatMs;
  }

  /**
   * Invalidates all active access tokens in Redis (`revoked:user:<id>` and
   * optional `banned:user:<id>`) and disconnects active WebSockets for a user.
   */
  async invalidateUserRedisAndSockets(
    userId: string,
    options?: { banReason?: string },
  ): Promise<void> {
    if (typeof this.redis?.set === 'function') {
      if (options?.banReason !== undefined) {
        await this.redis.set(
          `banned:user:${userId}`,
          options.banReason,
          30 * 24 * 3600,
        );
      }
      await this.redis.set(
        `revoked:user:${userId}`,
        createUserRevocationMarker(),
        this.getAccessExpirySeconds(),
      );
    }

    if (typeof this.socketService?.disconnectUser === 'function') {
      await this.socketService.disconnectUser(userId);
    }
  }

  /**
   * Revokes all sessions for a user across PostgreSQL (when `deleteDb !== false`),
   * Redis access-token markers, and WebSocket connections.
   */
  async revokeUserSessions(
    userId: string,
    options?: RevokeUserSessionsOptions,
  ): Promise<number> {
    let deletedCount = 0;
    const shouldDeleteDb = options?.deleteDb !== false;

    if (
      shouldDeleteDb &&
      typeof this.prisma?.session?.deleteMany === 'function'
    ) {
      const result = await this.prisma.session.deleteMany({
        where: { userId },
      });
      deletedCount = result?.count ?? 0;
    }

    await this.invalidateUserRedisAndSockets(userId, {
      banReason: options?.banReason,
    });

    return deletedCount;
  }

  /**
   * Revokes specific session IDs across optional PostgreSQL rows, Redis
   * session-revocation markers, and live WebSocket rooms.
   */
  async revokeSessions(
    sessionIds: string[],
    options?: RevokeSessionsOptions,
  ): Promise<void> {
    const uniqueIds = Array.from(
      new Set(
        sessionIds.filter((sid) => typeof sid === 'string' && sid.length > 0),
      ),
    );
    if (uniqueIds.length === 0) {
      return;
    }

    if (
      options?.deleteDb === true &&
      typeof this.prisma?.session?.deleteMany === 'function'
    ) {
      await this.prisma.session.deleteMany({
        where: {
          id: uniqueIds.length === 1 ? uniqueIds[0] : { in: uniqueIds },
          ...(options.userId ? { userId: options.userId } : {}),
        },
      });
    }

    const accessTtl = this.getAccessExpirySeconds();
    await Promise.all(
      uniqueIds.map(async (sid) => {
        if (typeof this.redis?.set === 'function') {
          await this.redis.set(`revoked:session:${sid}`, '1', accessTtl);
        }
        if (typeof this.socketService?.disconnectSession === 'function') {
          await this.socketService.disconnectSession(sid);
        }
      }),
    );
  }

  async clearUserBanAndRevocation(userId: string): Promise<void> {
    if (typeof this.redis?.del === 'function') {
      await this.redis.del(`banned:user:${userId}`, `revoked:user:${userId}`);
    }
  }
}
