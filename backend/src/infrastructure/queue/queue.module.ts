import { Global, Logger, Module, OnApplicationShutdown } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { BullModule } from '@nestjs/bullmq';
import Redis, { Cluster } from 'ioredis';
import { parseRedisConfig } from '../redis/redis.parser';
import { QUEUES } from './queues.constants';

let sharedBullConnection: Redis | Cluster | null = null;
const bullLogger = new Logger('QueueModule');

const queueModules = BullModule.registerQueueAsync(
  ...Object.values(QUEUES).map((name) => ({
    name,
    inject: [ConfigService],
    useFactory: (config: ConfigService) => {
      const { isCluster } = parseRedisConfig(config);
      // Per-queue hash tag distributes queues across Redis Cluster shards
      // (avoiding a single global `{bull}` hot shard) while co-locating every
      // key of a given queue in the same slot so BullMQ Lua scripts never hit CROSSSLOT.
      return isCluster ? { prefix: `{bull:${name}}` } : {};
    },
  })),
);

@Global()
@Module({
  imports: [
    BullModule.forRootAsync({
      inject: [ConfigService],
      useFactory: async (config: ConfigService) => {
        const { urls, isCluster } = parseRedisConfig(config);
        const retryStrategy = (times: number) => Math.min(times * 50, 2000);

        const connection = isCluster
          ? new Redis.Cluster(urls, {
              clusterRetryStrategy: retryStrategy,
              redisOptions: { maxRetriesPerRequest: null },
            })
          : new Redis(urls[0], {
              maxRetriesPerRequest: null,
              retryStrategy,
            });

        connection.on('error', (err: Error) => {
          bullLogger.error(`BullMQ Redis error: ${err.message}`);
        });
        sharedBullConnection = connection;

        return {
          connection,
          defaultJobOptions: {
            attempts: 3,
            backoff: {
              type: 'exponential',
              delay: 2000,
            },
            removeOnComplete: { count: 100, age: 3600 },
            removeOnFail: { count: 200, age: 86400 },
          },
        };
      },
    }),
    queueModules,
  ],
  exports: [BullModule, queueModules],
})
export class QueueModule implements OnApplicationShutdown {
  async onApplicationShutdown() {
    if (sharedBullConnection) {
      bullLogger.warn('BullMQ Redis connection closing...');
      await sharedBullConnection.quit().catch(() => undefined);
      sharedBullConnection = null;
      bullLogger.log('BullMQ Redis connection closed');
    }
  }
}
