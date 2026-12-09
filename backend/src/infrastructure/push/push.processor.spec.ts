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

  it('supports dataOnly high-priority pushes for Android inline actions and sets APNs category', async () => {
    messagingMock.sendEachForMulticast.mockResolvedValue({
      successCount: 1,
      failureCount: 0,
      responses: [{ success: true }],
    });

    await processor.process({
      name: PUSH_JOBS.SEND_TO_DEVICES,
      data: {
        action: 'SEND',
        tokens: ['tok-and'],
        title: 'Ahmed',
        body: 'On my way',
        dataOnly: true,
        category: 'OTLOB_CHAT',
        collapseKey: 'chat_c1',
        tag: 'chat_c1',
        data: { conversationId: 'c1', type: 'CHAT_MESSAGE' },
      },
    } as unknown as Job<PushJob>);

    const call = messagingMock.sendEachForMulticast.mock.calls[0][0];
    expect(call.notification).toBeUndefined();
    expect(call.android.priority).toBe('high');
    expect(call.android.collapseKey).toBe('chat_c1');
    expect(call.android.notification).toBeUndefined();
    expect(call.apns.headers['apns-push-type']).toBe('background');
    expect(call.apns.headers['apns-priority']).toBe('5');
    expect(call.apns.payload.aps.category).toBe('OTLOB_CHAT');
    expect(call.apns.payload.aps.threadId).toBe('chat_c1');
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

  it('compacts collapseKey longer than 64 bytes so APNs apns-collapse-id never exceeds Apple 64-byte limit', async () => {
    messagingMock.sendEachForMulticast.mockResolvedValue({
      successCount: 1,
      failureCount: 0,
      responses: [{ success: true }],
    });

    const longCollapseKey =
      'stale_order_123e4567-e89b-12d3-a456-426614174000_VENDOR_PENDING_TOO_LONG';
    expect(Buffer.byteLength(longCollapseKey, 'utf8')).toBeGreaterThan(64);

    await processor.process({
      name: PUSH_JOBS.SEND_TO_DEVICES,
      data: {
        action: 'SEND',
        tokens: ['tok-ios'],
        title: 'Stale Order',
        body: 'Needs review',
        collapseKey: longCollapseKey,
      },
    } as unknown as Job<PushJob>);

    const call = messagingMock.sendEachForMulticast.mock.calls[0][0];
    const apnsCollapseId = call.apns.headers['apns-collapse-id'] as string;
    expect(apnsCollapseId).toMatch(/^hk_[0-9a-f]{48}$/);
    expect(Buffer.byteLength(apnsCollapseId, 'utf8')).toBeLessThanOrEqual(64);
  });
});
