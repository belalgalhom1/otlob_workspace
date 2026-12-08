import { Job, UnrecoverableError } from 'bullmq';
import {
  DEFAULT_ANDROID_NOTIFICATION_CHANNEL_ID,
  PushProcessor,
} from './push.processor';
import { PUSH_JOBS } from '../queue/queues.constants';
import { PushJob } from './push.interface';

describe('PushProcessor', () => {
  const messagingMock = {
    sendEachForMulticast: jest.fn(),
  };

  const prismaMock = {
    device: {
      deleteMany: jest.fn(),
    },
  };

  let processor: PushProcessor;

  beforeEach(() => {
    jest.clearAllMocks();
    processor = new PushProcessor(messagingMock as any, prismaMock as any);
  });

  it('sends default sound and versioned high-importance Android channel for device notifications', async () => {
    messagingMock.sendEachForMulticast.mockResolvedValue({
      successCount: 1,
      failureCount: 0,
      responses: [{ success: true }],
    });

    const job = {
      name: PUSH_JOBS.SEND_TO_DEVICES,
      data: {
        action: 'SEND',
        tokens: ['token-1'],
        title: 'New Order',
        body: 'Order #101 placed',
        data: { orderId: 'ord-1' },
      },
    } as unknown as Job<PushJob>;

    await processor.process(job);

    expect(messagingMock.sendEachForMulticast).toHaveBeenCalledWith(
      expect.objectContaining({
        tokens: ['token-1'],
        notification: { title: 'New Order', body: 'Order #101 placed' },
        android: expect.objectContaining({
          priority: 'high',
          notification: expect.objectContaining({
            channelId: DEFAULT_ANDROID_NOTIFICATION_CHANNEL_ID,
            sound: 'default',
            defaultSound: true,
            defaultVibrateTimings: true,
            priority: 'max',
            visibility: 'public',
          }),
        }),
        apns: expect.objectContaining({
          payload: expect.objectContaining({
            aps: expect.objectContaining({
              contentAvailable: true,
              sound: 'default',
            }),
          }),
        }),
      }),
    );
  });

  it('removes unregistered/invalid FCM tokens from Prisma devices table', async () => {
    messagingMock.sendEachForMulticast.mockResolvedValue({
      successCount: 1,
      failureCount: 1,
      responses: [
        { success: true },
        {
          success: false,
          error: {
            code: 'messaging/registration-token-not-registered',
            message: 'Requested entity was not found.',
          },
        },
      ],
    });
    prismaMock.device.deleteMany.mockResolvedValue({ count: 1 });

    const job = {
      name: PUSH_JOBS.SEND_TO_DEVICES,
      data: {
        action: 'SEND',
        tokens: ['valid-tok', 'stale-tok'],
        title: 'Update',
        body: 'Body',
      },
    } as unknown as Job<PushJob>;

    const result = await processor.process(job);

    expect(result).toEqual({ success: 1, failed: 1, removed: 1 });
    expect(prismaMock.device.deleteMany).toHaveBeenCalledWith({
      where: { token: { in: ['stale-tok'] } },
    });
  });

  it('rejects unknown/legacy job names with UnrecoverableError', async () => {
    const job = {
      name: 'send_topic',
      data: {
        action: 'SEND',
        tokens: [],
        title: 'Legacy',
        body: 'Msg',
      },
    } as unknown as Job<PushJob>;

    await expect(processor.process(job)).rejects.toBeInstanceOf(
      UnrecoverableError,
    );
  });
});
