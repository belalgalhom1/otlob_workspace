import { Injectable, Logger } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { PushJob, PushSendOptions } from './push.interface';
import { QUEUES, PUSH_JOBS } from '../queue/queues.constants';

const FCM_MULTICAST_LIMIT = 500;

@Injectable()
export class PushService {
  private readonly logger = new Logger(PushService.name);

  constructor(@InjectQueue(QUEUES.PUSH) private pushQueue: Queue) {}

  async sendToDevices(
    tokens: string[],
    title: string,
    body: string,
    data?: Record<string, string>,
    options?: PushSendOptions,
  ) {
    const uniqueTokens = Array.from(
      new Set(
        (tokens ?? [])
          .map((t) => t?.trim())
          .filter((t): t is string => Boolean(t)),
      ),
    );
    if (uniqueTokens.length === 0) return;

    const optionFields: PushSendOptions = options
      ? {
          ...(options.ttlSeconds ? { ttlSeconds: options.ttlSeconds } : {}),
          ...(options.collapseKey ? { collapseKey: options.collapseKey } : {}),
          ...(options.tag ? { tag: options.tag } : {}),
          ...(options.channelId ? { channelId: options.channelId } : {}),
          ...(options.category ? { category: options.category } : {}),
          ...(options.dataOnly ? { dataOnly: true } : {}),
        }
      : {};

    if (uniqueTokens.length <= FCM_MULTICAST_LIMIT) {
      await this.addToQueue(PUSH_JOBS.SEND_TO_DEVICES, {
        action: 'SEND',
        tokens: uniqueTokens,
        title,
        body,
        data,
        ...optionFields,
      });
      return;
    }

    const jobs: Array<{ name: string; data: PushJob }> = [];
    for (let i = 0; i < uniqueTokens.length; i += FCM_MULTICAST_LIMIT) {
      jobs.push({
        name: PUSH_JOBS.SEND_TO_DEVICES,
        data: {
          action: 'SEND',
          tokens: uniqueTokens.slice(i, i + FCM_MULTICAST_LIMIT),
          title,
          body,
          data,
          ...optionFields,
        },
      });
    }

    try {
      await this.pushQueue.addBulk(jobs);
      this.logger.log(
        `🚀 Queued ${jobs.length} [${PUSH_JOBS.SEND_TO_DEVICES}] chunk job(s) (${uniqueTokens.length} token(s)).`,
      );
    } catch (error) {
      this.logger.error(
        `Failed to bulk queue [${PUSH_JOBS.SEND_TO_DEVICES}]: ${
          error instanceof Error ? error.message : String(error)
        }`,
      );
      throw error;
    }
  }

  private async addToQueue(jobName: string, payload: PushJob): Promise<void> {
    try {
      await this.pushQueue.add(jobName, payload);
      this.logger.log(`🚀 Queued [${jobName}] job.`);
    } catch (error) {
      this.logger.error(
        `Failed to queue [${jobName}]: ${
          error instanceof Error ? error.message : String(error)
        }`,
      );
      throw error;
    }
  }
}
