import { Inject, Logger } from '@nestjs/common';
import { createHash } from 'crypto';
import { PushNotificationErrors } from 'src/common/constants/response.constants';
import { Processor, WorkerHost } from '@nestjs/bullmq';
import { Job, UnrecoverableError } from 'bullmq';
import { AndroidConfig, ApnsConfig, Messaging } from 'firebase-admin/messaging';
import { PrismaService } from '../prisma/prisma.service';
import { FIREBASE_MESSAGING } from './firebase.provider';
import { PushJob, PushSendOptions } from './push.interface';
import { QUEUES, PUSH_JOBS } from '../queue/queues.constants';

const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

export const DEFAULT_ANDROID_NOTIFICATION_CHANNEL_ID = 'otlob_notifications_v2';

export const FCM_CONFIG: {
  android: AndroidConfig;
  apns: ApnsConfig;
} = {
  android: {
    priority: 'high',
    notification: {
      channelId: DEFAULT_ANDROID_NOTIFICATION_CHANNEL_ID,
      sound: 'default',
      defaultSound: true,
      defaultVibrateTimings: true,
      priority: 'max',
      visibility: 'public',
    },
  },
  apns: {
    headers: {
      'apns-priority': '10',
      'apns-push-type': 'alert',
    },
    payload: {
      aps: {
        contentAvailable: true,
        sound: 'default',
      },
    },
  },
};

@Processor(QUEUES.PUSH, { concurrency: 50 })
export class PushProcessor extends WorkerHost {
  private readonly logger = new Logger(PushProcessor.name);

  constructor(
    @Inject(FIREBASE_MESSAGING) private messaging: Messaging,
    private prisma: PrismaService,
  ) {
    super();
  }

  async process(job: Job<PushJob>): Promise<unknown> {
    const {
      tokens,
      title,
      body,
      data,
      ttlSeconds,
      collapseKey,
      tag,
      channelId,
      category,
      dataOnly,
    } = job.data;
    const options: PushSendOptions = {
      ttlSeconds,
      collapseKey,
      tag,
      channelId,
      category,
      dataOnly,
    };

    switch (job.name) {
      case PUSH_JOBS.SEND_TO_DEVICES:
        if (!tokens || tokens.length === 0)
          return { skipped: true, reason: 'No tokens' };
        if (!dataOnly && (!title || !body))
          throw new UnrecoverableError(
            'Missing required fields: title and body',
          );
        return this.handleSendToDevices(
          tokens,
          { title: title ?? '', body: body ?? '' },
          this.stringifyData(data),
          options,
        );

      default:
        throw new UnrecoverableError(`Unknown job name: ${job.name}`);
    }
  }

  private buildPlatformConfig(
    options: PushSendOptions,
    data?: Record<string, string>,
  ): {
    android: AndroidConfig;
    apns: ApnsConfig;
  } {
    const apnsCategory = options.category || data?.category;
    const hasCustomOptions = Boolean(
      options.ttlSeconds ||
      options.collapseKey ||
      options.tag ||
      options.channelId ||
      options.dataOnly ||
      apnsCategory,
    );
    if (!hasCustomOptions) {
      return FCM_CONFIG;
    }

    const ttlMs =
      options.ttlSeconds && options.ttlSeconds > 0
        ? Math.round(options.ttlSeconds * 1000)
        : undefined;
    const apnsExpiry =
      options.ttlSeconds && options.ttlSeconds > 0
        ? String(Math.floor(Date.now() / 1000) + Math.round(options.ttlSeconds))
        : undefined;

    const android: AndroidConfig = options.dataOnly
      ? {
          priority: 'high',
          ...(ttlMs ? { ttl: ttlMs } : {}),
          ...(options.collapseKey ? { collapseKey: options.collapseKey } : {}),
        }
      : {
          ...FCM_CONFIG.android,
          ...(ttlMs ? { ttl: ttlMs } : {}),
          ...(options.collapseKey ? { collapseKey: options.collapseKey } : {}),
          notification: {
            ...FCM_CONFIG.android.notification,
            channelId:
              options.channelId || DEFAULT_ANDROID_NOTIFICATION_CHANNEL_ID,
            ...(options.tag ? { tag: options.tag } : {}),
          },
        };

    const apnsCollapseId = options.collapseKey
      ? this.formatApnsCollapseId(options.collapseKey)
      : undefined;

    return {
      android,
      apns: {
        headers: {
          ...FCM_CONFIG.apns.headers,
          ...(options.dataOnly
            ? { 'apns-priority': '5', 'apns-push-type': 'background' }
            : {}),
          ...(apnsExpiry ? { 'apns-expiration': apnsExpiry } : {}),
          ...(apnsCollapseId ? { 'apns-collapse-id': apnsCollapseId } : {}),
        },
        payload: {
          aps: {
            ...FCM_CONFIG.apns.payload!.aps,
            ...(apnsCategory ? { category: apnsCategory } : {}),
            ...(options.tag || options.collapseKey
              ? { threadId: options.tag || options.collapseKey }
              : {}),
          },
        },
      },
    };
  }

  private async handleSendToDevices(
    tokens: string[],
    notification: { title: string; body: string },
    data: Record<string, string>,
    options: PushSendOptions = {},
  ) {
    const chunks = this.chunkArray(tokens, 500);
    const platformConfig = this.buildPlatformConfig(options, data);
    let successCount = 0;
    let failureCount = 0;
    const invalidTokens: string[] = [];
    const batchErrors: { index: number; error: unknown }[] = [];

    for (const [index, chunkTokens] of chunks.entries()) {
      try {
        const response = await this.messaging.sendEachForMulticast({
          tokens: chunkTokens,
          ...(options.dataOnly ? {} : { notification }),
          data,
          ...platformConfig,
        });

        successCount += response.successCount;
        failureCount += response.failureCount;

        response.responses.forEach((resp, idx) => {
          if (!resp.success) {
            const token = chunkTokens[idx];
            const tokenSuffix = token ? `...${token.slice(-10)}` : 'unknown';
            const errorCode = resp.error?.code ?? 'unknown_error';
            const errorMessage = resp.error?.message ?? 'Unknown FCM error';

            if (INVALID_TOKEN_CODES.has(errorCode)) {
              if (token) invalidTokens.push(token);
              this.logger.warn(
                `🗑️ Invalid FCM token (${tokenSuffix}) flagged for cleanup: [${errorCode}] ${errorMessage}`,
              );
            } else {
              this.logger.error(
                `❌ FCM send failed for token (${tokenSuffix}): [${errorCode}] ${errorMessage}`,
              );
            }
          }
        });
      } catch (error: unknown) {
        this.logger.error(
          `❌ Batch ${index + 1} failed: ${(error as Error).message}`,
        );
        batchErrors.push({ index, error });
      }
    }

    if (invalidTokens.length > 0) {
      await this.cleanupTokens(invalidTokens);
    }

    if (batchErrors.length > 0) {
      this.logger.warn(
        `⚠️ ${batchErrors.length}/${chunks.length} batches failed`,
      );
      throw new Error(PushNotificationErrors.ALL_BATCHES_FAILED);
    }

    this.logger.log(
      `📊 Send result — success: ${successCount}, failed: ${failureCount}, removed: ${invalidTokens.length}`,
    );
    return {
      success: successCount,
      failed: failureCount,
      removed: invalidTokens.length,
    };
  }

  private async cleanupTokens(tokens: string[]) {
    const unique = [...new Set(tokens)];
    this.logger.log(`🧹 Removing ${unique.length} invalid tokens...`);
    try {
      await this.prisma.device.deleteMany({
        where: { token: { in: unique } },
      });
    } catch (error: unknown) {
      this.logger.error(
        `❌ Failed to cleanup tokens: ${(error as Error).message}`,
        (error as Error).stack,
      );
    }
  }

  /**
   * Apple APNs rejects `apns-collapse-id` headers exceeding 64 UTF-8 bytes
   * with `InvalidCollapseId`, so compact longer keys deterministically.
   */
  private formatApnsCollapseId(collapseKey: string): string {
    if (Buffer.byteLength(collapseKey, 'utf8') <= 64) {
      return collapseKey;
    }
    const digest = createHash('sha256')
      .update(collapseKey, 'utf8')
      .digest('hex')
      .slice(0, 48);
    return `hk_${digest}`;
  }

  private stringifyData(
    data: Record<string, unknown> | undefined,
  ): Record<string, string> {
    if (!data) return {};
    return Object.fromEntries(
      Object.entries(data)
        .filter(([, v]) => v !== undefined && v !== null)
        .map(([k, v]) => [k, typeof v === 'string' ? v : JSON.stringify(v)]),
    );
  }

  private chunkArray<T>(array: T[], size: number): T[][] {
    const result: T[][] = [];
    for (let i = 0; i < array.length; i += size) {
      result.push(array.slice(i, i + size));
    }
    return result;
  }
}
