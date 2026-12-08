import { Language, NotificationType } from '@prisma/client';
import { PushService } from '../../infrastructure/push/push.service';
import { PushProcessor } from '../../infrastructure/push/push.processor';
import { NotificationsService, SOCKET_EVENTS } from './notifications.service';
import { EventsProcessor } from '../events/events.processor';
import {
  EVENT_JOBS,
  PUSH_JOBS,
} from '../../infrastructure/queue/queues.constants';
import { AnnouncementAudience } from './dto/dispatch-announcement.dto';

describe('Notifications Hardening & Enterprise Guarantees', () => {
  describe('PushService chunking & error bubbling', () => {
    it('splits >500 deduplicated tokens into independent BullMQ chunk jobs', async () => {
      const tokens = Array.from({ length: 1050 }, (_, i) => `tok-${i}`);
      tokens.push('tok-0', 'tok-1', '');
      const pushQueue: any = {
        add: jest.fn(),
        addBulk: jest.fn().mockResolvedValue([]),
      };
      const service = new PushService(pushQueue);

      await service.sendToDevices(
        tokens,
        'Hello',
        'World',
        { orderId: 'o-1' },
        {
          ttlSeconds: 45,
          collapseKey: 'order_o-1',
          tag: 'order_o-1',
        },
      );

      expect(pushQueue.add).not.toHaveBeenCalled();
      expect(pushQueue.addBulk).toHaveBeenCalledTimes(1);
      const jobs = pushQueue.addBulk.mock.calls[0][0];
      expect(jobs).toHaveLength(3);
      expect(jobs[0].name).toBe(PUSH_JOBS.SEND_TO_DEVICES);
      expect(jobs[0].data.tokens).toHaveLength(500);
      expect(jobs[1].data.tokens).toHaveLength(500);
      expect(jobs[2].data.tokens).toHaveLength(50);
      expect(jobs[0].data.ttlSeconds).toBe(45);
      expect(jobs[0].data.collapseKey).toBe('order_o-1');
    });

    it('rethrows when queue insertion fails instead of swallowing', async () => {
      const pushQueue: any = {
        add: jest.fn().mockRejectedValue(new Error('Redis down')),
      };
      const service = new PushService(pushQueue);

      await expect(
        service.sendToDevices(['tok-1'], 'Title', 'Body'),
      ).rejects.toThrow('Redis down');
    });
  });

  describe('PushProcessor TTL, collapseKey & partial batch retry', () => {
    it('applies TTL, collapseKey and Android tag cleanly to FCM payload', async () => {
      const messagingMock: any = {
        sendEachForMulticast: jest.fn().mockResolvedValue({
          successCount: 1,
          failureCount: 0,
          responses: [{ success: true, messageId: 'm-1' }],
        }),
      };
      const processor = new PushProcessor(messagingMock, {
        device: { deleteMany: jest.fn() },
      } as any);

      await processor.process({
        name: PUSH_JOBS.SEND_TO_DEVICES,
        data: {
          action: 'SEND',
          tokens: ['tok-1'],
          title: 'New Delivery',
          body: 'Order ORD-1',
          ttlSeconds: 45,
          collapseKey: 'dispatch_d-1',
          tag: 'dispatch_d-1',
        },
      } as any);

      const sent = messagingMock.sendEachForMulticast.mock.calls[0][0];
      expect(sent.android.ttl).toBe(45_000);
      expect(sent.android.collapseKey).toBe('dispatch_d-1');
      expect(sent.android.notification.tag).toBe('dispatch_d-1');
      expect(sent.apns.headers['apns-collapse-id']).toBe('dispatch_d-1');
      expect(Number(sent.apns.headers['apns-expiration'])).toBeGreaterThan(
        Math.floor(Date.now() / 1000),
      );
    });

    it('throws on partial batch failure so failed batches retry', async () => {
      const tokens = Array.from({ length: 600 }, (_, i) => `t-${i}`);
      const messagingMock: any = {
        sendEachForMulticast: jest
          .fn()
          .mockResolvedValueOnce({
            successCount: 500,
            failureCount: 0,
            responses: [],
          })
          .mockRejectedValueOnce(new Error('FCM timeout')),
      };
      const processor = new PushProcessor(messagingMock, {
        device: { deleteMany: jest.fn() },
      } as any);

      await expect(
        processor.process({
          name: PUSH_JOBS.SEND_TO_DEVICES,
          data: {
            action: 'SEND',
            tokens,
            title: 'Alert',
            body: 'Msg',
          },
        } as any),
      ).rejects.toThrow();
    });
  });

  describe('NotificationsService filtering, ephemeral mode, read-sync & 4KB guard', () => {
    it('skips DB/socket for banned or missing users in createMany', async () => {
      const prisma: any = {
        user: {
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'u-active',
              language: Language.EN,
              devices: [{ token: 'tok-active' }],
              notificationSettings: null,
            },
          ]),
        },
        notification: { createMany: jest.fn().mockResolvedValue({ count: 1 }) },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      const records = await service.createMany([
        {
          userId: 'u-active',
          title: 'Hi',
          type: NotificationType.SYSTEM,
        },
        {
          userId: 'u-banned',
          title: 'Hi',
          type: NotificationType.SYSTEM,
        },
      ]);

      expect(records).toHaveLength(1);
      expect(prisma.notification.createMany).toHaveBeenCalledTimes(1);
      const inserted = prisma.notification.createMany.mock.calls[0][0].data;
      expect(inserted).toHaveLength(1);
      expect(inserted[0].userId).toBe('u-active');
      expect(socketService.emitToUser).toHaveBeenCalledTimes(1);
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-active',
        SOCKET_EVENTS.NOTIFICATION,
        expect.any(Object),
      );
    });

    it('skips DB persistence and notification.new socket when persist is false', async () => {
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'drv-u1',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [{ token: 'tok-drv' }],
            notificationSettings: null,
          }),
        },
        notification: { create: jest.fn() },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      await service.create({
        userId: 'drv-u1',
        title: 'New Delivery Request',
        type: NotificationType.ORDER_UPDATE,
        persist: false,
        ttlSeconds: 45,
        collapseKey: 'dispatch_1',
        data: { dispatchId: '1', kind: 'dispatch' },
      });

      expect(prisma.notification.create).not.toHaveBeenCalled();
      expect(socketService.emitToUser).not.toHaveBeenCalled();
      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-drv'],
        'New Delivery Request',
        'New Delivery Request',
        expect.objectContaining({ dispatchId: '1', kind: 'dispatch' }),
        expect.objectContaining({ ttlSeconds: 45, collapseKey: 'dispatch_1' }),
      );
    });

    it('enforces ticketUpdates preference and truncates oversized FCM data safely', async () => {
      const prisma: any = {
        user: {
          findUnique: jest
            .fn()
            .mockResolvedValueOnce({
              id: 'u-muted-ticket',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-1' }],
              notificationSettings: {
                pushEnabled: true,
                orderUpdates: true,
                chatMessages: true,
                promotions: true,
                system: true,
                ticketUpdates: false,
              },
            })
            .mockResolvedValueOnce({
              id: 'u-long',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-long' }],
              notificationSettings: null,
            }),
        },
        notification: {
          create: jest.fn().mockResolvedValue({
            id: 'n-1',
            title: 't',
            titleAr: null,
            body: null,
            bodyAr: null,
            type: NotificationType.TICKET_UPDATE,
            data: null,
            createdAt: new Date(),
          }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      await service.create({
        userId: 'u-muted-ticket',
        title: 'Ticket Updated',
        type: NotificationType.TICKET_UPDATE,
      });
      expect(pushService.sendToDevices).not.toHaveBeenCalled();

      const hugeBody = 'A'.repeat(4000);
      await service.create({
        userId: 'u-long',
        title: 'Long Update',
        body: hugeBody,
        bodyAr: 'ب'.repeat(4000),
        type: NotificationType.SYSTEM,
        data: {
          orderId: 'ord-keep',
          customNote: 'X'.repeat(4000),
        },
      });
      const sentData = pushService.sendToDevices.mock.calls[0][3];
      expect(sentData.orderId).toBe('ord-keep');
      expect(sentData.customNote.length).toBeLessThanOrEqual(201);
      expect(
        Buffer.byteLength(JSON.stringify(sentData), 'utf8'),
      ).toBeLessThanOrEqual(3900);
    });

    it('clears all notifications (read and unread) via deleteAll and emits cleared sync event', async () => {
      const prisma: any = {
        notification: {
          deleteMany: jest.fn().mockResolvedValue({ count: 7 }),
        },
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        {} as any,
        socketService,
      );

      const res = await service.deleteAll('u-clear');
      expect(prisma.notification.deleteMany).toHaveBeenCalledWith({
        where: { userId: 'u-clear' },
      });
      expect(res).toEqual({ deleted: 7 });
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-clear',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { all: true, cleared: true },
      );
    });

    it('uses deterministic notification IDs and skipDuplicates for announcement retries', async () => {
      const prisma: any = {
        user: {
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'u-1',
              language: Language.AR,
              devices: [{ token: 'tok-1' }],
              notificationSettings: null,
            },
          ]),
        },
        notification: {
          createMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      const dto = {
        audience: AnnouncementAudience.ALL,
        title: 'Promo',
        body: 'Sale',
      };
      await service.processAnnouncementBatch({ dto, broadcastId: 'bcast-1' });
      const firstId =
        prisma.notification.createMany.mock.calls[0][0].data[0].id;
      expect(
        prisma.notification.createMany.mock.calls[0][0].skipDuplicates,
      ).toBe(true);

      await service.processAnnouncementBatch({ dto, broadcastId: 'bcast-1' });
      const secondId =
        prisma.notification.createMany.mock.calls[1][0].data[0].id;
      expect(secondId).toBe(firstId);
    });

    it('uses keyset pagination (id: { gt: cursor }) instead of cursor/skip in processAnnouncementBatch', async () => {
      const prisma: any = {
        user: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        notification: {
          createMany: jest.fn(),
        },
      };
      const service = new NotificationsService(
        prisma,
        { sendToDevices: jest.fn() } as any,
        { emitToUser: jest.fn() } as any,
      );

      await service.processAnnouncementBatch({
        dto: {
          audience: AnnouncementAudience.ALL,
          title: 'Maintenance',
          body: 'Tonight',
        },
        broadcastId: 'bcast-keyset',
        cursor: 'u-500',
      });

      const queryArgs = prisma.user.findMany.mock.calls[0][0];
      expect(queryArgs.where).toMatchObject({
        isBanned: false,
        deletedAt: null,
        id: { gt: 'u-500' },
      });
      expect(queryArgs.cursor).toBeUndefined();
      expect(queryArgs.skip).toBeUndefined();
    });

    it('emits notification.read socket event on markRead, markOneRead, deleteOne, and deleteAllRead', async () => {
      const prisma: any = {
        notification: {
          findUnique: jest.fn().mockResolvedValue({
            id: '00000000-0000-4000-8000-000000000001',
            userId: 'u-1',
            isRead: false,
          }),
          count: jest.fn().mockResolvedValue(1),
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
          update: jest.fn().mockResolvedValue({
            id: '00000000-0000-4000-8000-000000000001',
            userId: 'u-1',
            isRead: true,
          }),
          deleteMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        {} as any,
        socketService,
      );
      const id = '00000000-0000-4000-8000-000000000001';

      await service.markOneRead('u-1', id);
      await service.markRead('u-1', {});
      await service.deleteOne('u-1', id);
      await service.deleteAllRead('u-1');

      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-1',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { ids: [id] },
      );
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-1',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { all: true },
      );
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-1',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { deletedIds: [id] },
      );
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-1',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { deletedRead: true },
      );

      prisma.notification.deleteMany.mockResolvedValueOnce({ count: 0 });
      await expect(service.deleteOne('u-1', id)).rejects.toThrow(
        'notification.error.not_found',
      );
    });

    it('injects type and notificationId into persisted pushes, while omitting notificationId for ephemeral pushes', async () => {
      const prisma: any = {
        notification: {
          create: jest.fn().mockResolvedValue({
            id: 'notif-persisted-1',
            userId: 'u-1',
            title: 'Ticket Updated',
            titleAr: 'تم تحديث التذكرة',
            body: 'In Progress',
            bodyAr: 'قيد المعالجة',
            type: NotificationType.TICKET_UPDATE,
            data: { ticketId: 'tick-1' },
            isRead: false,
            createdAt: new Date(),
          }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-1',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [{ token: 'tok-u1' }],
            notificationSettings: null,
          }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      await service.create({
        userId: 'u-1',
        title: 'Ticket Updated',
        body: 'In Progress',
        type: NotificationType.TICKET_UPDATE,
        data: { ticketId: 'tick-1' },
      });

      expect(pushService.sendToDevices).toHaveBeenLastCalledWith(
        ['tok-u1'],
        'Ticket Updated',
        'In Progress',
        expect.objectContaining({
          type: NotificationType.TICKET_UPDATE,
          notificationId: 'notif-persisted-1',
          ticketId: 'tick-1',
        }),
      );

      await service.create({
        userId: 'u-1',
        title: 'New Dispatch',
        body: 'Order #1',
        type: NotificationType.ORDER_UPDATE,
        persist: false,
        data: { dispatchId: 'disp-1', type: 'DISPATCH' },
      });

      const ephemeralData = pushService.sendToDevices.mock.calls[1][3];
      expect(ephemeralData.type).toBe('DISPATCH');
      expect(ephemeralData.notificationId).toBeUndefined();
    });

    it('routes EVENT_JOBS.BROADCAST_ANNOUNCEMENT inside EventsProcessor with Redis idempotency', async () => {
      const notificationsService: any = {
        processAnnouncementBatch: jest
          .fn()
          .mockResolvedValue({ processed: 2, pushed: 2 }),
      };
      const redisClient: any = {
        get: jest
          .fn()
          .mockResolvedValueOnce(null)
          .mockResolvedValueOnce('DONE'),
        set: jest.fn().mockResolvedValue('OK'),
        del: jest.fn().mockResolvedValue(1),
      };
      const proc = new EventsProcessor(
        {} as any,
        {} as any,
        notificationsService,
        {} as any,
        { getClient: () => redisClient } as any,
      );

      const dto = {
        audience: AnnouncementAudience.ADMINS,
        title: 'Notice',
        body: 'Maintenance',
      };
      const job = {
        name: EVENT_JOBS.BROADCAST_ANNOUNCEMENT,
        data: { dto, broadcastId: 'b-99' },
      } as any;

      const res1 = await proc.process(job);
      const res2 = await proc.process(job);

      expect(
        notificationsService.processAnnouncementBatch,
      ).toHaveBeenCalledTimes(1);
      expect(
        notificationsService.processAnnouncementBatch,
      ).toHaveBeenCalledWith({
        dto,
        broadcastId: 'b-99',
      });
      expect(res1).toEqual({ processed: 2, pushed: 2 });
      expect(res2).toEqual({ skipped: true });
    });
  });
});
