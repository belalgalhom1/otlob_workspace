import {
  DevicePlatform,
  Language,
  MessageType,
  NotificationType,
  OrderStatus,
  OrderType,
  OrderVendorFulfillmentStatus,
  Role,
} from '@prisma/client';
import { PushService } from '../../infrastructure/push/push.service';
import { PushProcessor } from '../../infrastructure/push/push.processor';
import { NotificationsService, SOCKET_EVENTS } from './notifications.service';
import { EventsProcessor } from '../events/events.processor';
import { ChatListener } from '../../common/listeners/chat.listener';
import { DriverListener } from '../../common/listeners/driver.listener';
import { NotificationListener } from '../../common/listeners/notification.listener';
import { OrderListener } from '../../common/listeners/order.listener';
import { ShiftListener } from '../../common/listeners/shift.listener';
import { DispatchEventsHandler } from '../events/dispatch-events.handler';
import { OrderEventsHandler } from '../events/order-events.handler';
import { TicketsService } from '../tickets/tickets.service';
import { EVENTS } from '../../common/events/event-names';
import {
  ChatMessageReadEvent,
  ChatMessageSentEvent,
  DriverApprovedEvent,
  DriverAssistRequestedEvent,
  DriverBreakDecidedEvent,
  OrderCancelledEvent,
  OrderCreatedEvent,
  OrderFulfillmentDecidedEvent,
  OrderSettledEvent,
  OrderStatusChangedEvent,
  OrderVendorRejectedEvent,
  ShiftReminderEvent,
  TicketCreatedEvent,
} from '../../common/events';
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
                paymentUpdates: true,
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

    it('enforces paymentUpdates independently from system preference', async () => {
      const prisma: any = {
        user: {
          findUnique: jest
            .fn()
            .mockResolvedValueOnce({
              id: 'u-muted-payment',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-pay' }],
              notificationSettings: {
                pushEnabled: true,
                orderUpdates: true,
                chatMessages: true,
                promotions: true,
                system: true,
                ticketUpdates: true,
                paymentUpdates: false,
              },
            })
            .mockResolvedValueOnce({
              id: 'u-muted-payment',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-pay' }],
              notificationSettings: {
                pushEnabled: true,
                orderUpdates: true,
                chatMessages: true,
                promotions: true,
                system: true,
                ticketUpdates: true,
                paymentUpdates: false,
              },
            })
            .mockResolvedValueOnce({
              id: 'u-muted-system',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-sys' }],
              notificationSettings: {
                pushEnabled: true,
                orderUpdates: true,
                chatMessages: true,
                promotions: true,
                system: false,
                ticketUpdates: true,
                paymentUpdates: true,
              },
            })
            .mockResolvedValueOnce({
              id: 'u-muted-system',
              isBanned: false,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-sys' }],
              notificationSettings: {
                pushEnabled: true,
                orderUpdates: true,
                chatMessages: true,
                promotions: true,
                system: false,
                ticketUpdates: true,
                paymentUpdates: true,
              },
            }),
        },
        notification: {
          create: jest.fn().mockImplementation(async ({ data }: any) => ({
            id: `n-${data.type}`,
            title: data.title,
            titleAr: data.titleAr ?? null,
            body: data.body ?? null,
            bodyAr: data.bodyAr ?? null,
            type: data.type,
            data: data.data ?? null,
            createdAt: new Date(),
          })),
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
        userId: 'u-muted-payment',
        title: 'Wallet Credited',
        type: NotificationType.PAYMENT,
      });
      expect(pushService.sendToDevices).not.toHaveBeenCalled();

      await service.create({
        userId: 'u-muted-payment',
        title: 'Shift Reminder',
        type: NotificationType.SYSTEM,
      });
      expect(pushService.sendToDevices).toHaveBeenCalledTimes(1);
      expect(pushService.sendToDevices).toHaveBeenLastCalledWith(
        ['tok-pay'],
        'Shift Reminder',
        'Shift Reminder',
        expect.objectContaining({ type: NotificationType.SYSTEM }),
      );

      pushService.sendToDevices.mockClear();

      await service.create({
        userId: 'u-muted-system',
        title: 'Shift Notice',
        type: NotificationType.SYSTEM,
      });
      expect(pushService.sendToDevices).not.toHaveBeenCalled();

      await service.create({
        userId: 'u-muted-system',
        title: 'Payout Completed',
        type: NotificationType.PAYMENT,
      });
      expect(pushService.sendToDevices).toHaveBeenCalledTimes(1);
      expect(pushService.sendToDevices).toHaveBeenLastCalledWith(
        ['tok-sys'],
        'Payout Completed',
        'Payout Completed',
        expect.objectContaining({ type: NotificationType.PAYMENT }),
      );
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
      expect(ephemeralData.category).toBe('OTLOB_DISPATCH');
      expect(ephemeralData.notificationId).toBeUndefined();
    });

    it('routes CHAT_MESSAGE as dataOnly on Android and native notification + category on iOS', async () => {
      const prisma: any = {
        notification: {
          create: jest.fn().mockResolvedValue({
            id: 'notif-chat-1',
            userId: 'u-chat',
            title: 'Ahmed',
            titleAr: 'أحمد',
            body: 'Hello!',
            bodyAr: 'مرحباً!',
            type: NotificationType.CHAT_MESSAGE,
            data: { conversationId: 'conv-99' },
            isRead: false,
            createdAt: new Date(),
          }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-chat',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [
              { token: 'tok-android', platform: DevicePlatform.ANDROID },
              { token: 'tok-ios', platform: DevicePlatform.IOS },
            ],
            notificationSettings: null,
          }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(prisma, pushService, {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      } as any);

      await service.create({
        userId: 'u-chat',
        title: 'Ahmed',
        titleAr: 'أحمد',
        body: 'Hello!',
        bodyAr: 'مرحباً!',
        type: NotificationType.CHAT_MESSAGE,
        collapseKey: 'chat_conv-99',
        tag: 'chat_conv-99',
        data: { conversationId: 'conv-99' },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-android'],
        'Ahmed',
        'Hello!',
        expect.objectContaining({
          type: NotificationType.CHAT_MESSAGE,
          category: 'OTLOB_CHAT',
          notificationId: 'notif-chat-1',
          conversationId: 'conv-99',
          lang: Language.EN,
        }),
        expect.objectContaining({
          collapseKey: 'chat_conv-99',
          tag: 'chat_conv-99',
          category: 'OTLOB_CHAT',
          dataOnly: true,
        }),
      );
      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-ios'],
        'Ahmed',
        'Hello!',
        expect.objectContaining({
          type: NotificationType.CHAT_MESSAGE,
          category: 'OTLOB_CHAT',
          notificationId: 'notif-chat-1',
          conversationId: 'conv-99',
        }),
        expect.objectContaining({
          collapseKey: 'chat_conv-99',
          tag: 'chat_conv-99',
          category: 'OTLOB_CHAT',
        }),
      );
      const iosOptions = pushService.sendToDevices.mock.calls[1][4];
      expect(iosOptions.dataOnly).toBeUndefined();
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

    it('routes DISPATCH and assist_offer pushes as dataOnly with actionable categories on Android', async () => {
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'drv-u2',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [
              { token: 'tok-drv-and', platform: DevicePlatform.ANDROID },
              { token: 'tok-drv-ios', platform: DevicePlatform.IOS },
            ],
            notificationSettings: null,
          }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(prisma, pushService, {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      } as any);

      await service.create({
        userId: 'drv-u2',
        title: 'New Delivery Request',
        body: '45 EGP • 2.4km',
        type: NotificationType.ORDER_UPDATE,
        persist: false,
        ttlSeconds: 45,
        collapseKey: 'dispatch_d-77',
        tag: 'dispatch_d-77',
        data: { dispatchId: 'd-77', orderId: 'o-77', type: 'DISPATCH' },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-drv-and'],
        'New Delivery Request',
        '45 EGP • 2.4km',
        expect.objectContaining({
          category: 'OTLOB_DISPATCH',
          dispatchId: 'd-77',
        }),
        expect.objectContaining({
          ttlSeconds: 45,
          collapseKey: 'dispatch_d-77',
          category: 'OTLOB_DISPATCH',
          dataOnly: true,
        }),
      );

      await service.create({
        userId: 'drv-u2',
        title: 'Assist offer',
        body: '40 EGP',
        type: NotificationType.ORDER_UPDATE,
        persist: false,
        ttlSeconds: 60,
        collapseKey: 'assist_offer_req-7',
        tag: 'assist_offer_req-7',
        data: { requestId: 'req-7', orderId: 'o-77', action: 'assist_offer' },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-drv-and'],
        'Assist offer',
        '40 EGP',
        expect.objectContaining({
          category: 'OTLOB_ASSIST',
          requestId: 'req-7',
        }),
        expect.objectContaining({
          ttlSeconds: 60,
          category: 'OTLOB_ASSIST',
          dataOnly: true,
        }),
      );
    });

    it('handles concurrent delete on markOneRead cleanly and skips empty socket read-sync broadcasts', async () => {
      const id = '00000000-0000-4000-8000-000000000002';
      const prisma: any = {
        notification: {
          findUnique: jest.fn().mockResolvedValue({
            id,
            userId: 'u-race',
            isRead: false,
          }),
          update: jest
            .fn()
            .mockRejectedValue(
              Object.assign(new Error('missing'), { code: 'P2025' }),
            ),
          updateMany: jest.fn().mockResolvedValue({ count: 0 }),
          deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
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

      await expect(service.markOneRead('u-race', id)).rejects.toThrow(
        'notification.error.not_found',
      );
      await service.markRead('u-race', {});
      await service.deleteAllRead('u-race');
      await service.deleteAll('u-race');

      expect(socketService.emitToUser).not.toHaveBeenCalled();
    });

    it('enriches listener and handler payloads with collapseKey, tag, and routing metadata', async () => {
      const eventsQueue: any = { add: jest.fn().mockResolvedValue(undefined) };
      const driverListener = new DriverListener(
        { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
        eventsQueue,
      );
      await driverListener.handleBreakDecided(
        new DriverBreakDecidedEvent('drv-1', 'u-drv-1', 'brk-9', 'approved'),
      );
      expect(eventsQueue.add).toHaveBeenCalledWith(
        EVENT_JOBS.NOTIFY,
        expect.objectContaining({
          dto: expect.objectContaining({
            collapseKey: 'break_brk-9',
            tag: 'break_brk-9',
            data: expect.objectContaining({
              kind: 'break',
              type: 'DRIVER_BREAK_APPROVED',
              action: 'approved',
              breakId: 'brk-9',
            }),
          }),
        }),
      );

      eventsQueue.add.mockClear();
      const shiftListener = new ShiftListener(eventsQueue);
      await shiftListener.handleShiftReminder(
        new ShiftReminderEvent(
          'u-drv-1',
          'shf-3',
          'zone-1',
          'Maadi',
          'المعادي',
        ),
      );
      expect(eventsQueue.add).toHaveBeenCalledWith(
        EVENT_JOBS.NOTIFY,
        expect.objectContaining({
          dto: expect.objectContaining({
            collapseKey: 'shift_shf-3',
            tag: 'shift_shf-3',
          }),
        }),
      );

      const notificationsService: any = {
        create: jest.fn().mockResolvedValue({}),
        createMany: jest.fn().mockResolvedValue([]),
      };
      const prisma: any = {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            zoneId: 'z-1',
            orderType: 'STANDARD',
            customer: { userId: 'u-c1' },
            orderVendorFulfillments: [],
            driver: null,
          }),
        },
        user: {
          findMany: jest.fn().mockResolvedValue([{ id: 'adm-1' }]),
        },
        driver: {
          findMany: jest.fn().mockResolvedValue([{ userId: 'u-d1' }]),
        },
        orderVendorFulfillment: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        orderDeliveryGroup: {
          findMany: jest.fn().mockResolvedValue([]),
        },
      };
      const dispatchHandler = new DispatchEventsHandler(
        { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
        notificationsService,
        {} as any,
        prisma,
      );
      await dispatchHandler.handleDriverAssistRequested(
        new DriverAssistRequestedEvent(
          'req-11',
          'u-d0',
          'ord-11',
          'ORD-011',
          'dg-1',
          'Flat tire',
          null,
        ),
      );
      expect(notificationsService.createMany).toHaveBeenCalledWith([
        expect.objectContaining({
          userId: 'adm-1',
          dedupeKey: 'assist_requested:req-11:adm-1',
          collapseKey: 'assist_req_req-11',
          tag: 'assist_req_req-11',
          data: expect.objectContaining({
            kind: 'assist_request',
            type: 'ASSIST_REQUESTED',
            orderNumber: 'ORD-011',
          }),
        }),
      ]);

      notificationsService.createMany.mockClear();
      const orderHandler = new OrderEventsHandler(
        { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
        notificationsService,
        { recordCancellation: jest.fn().mockResolvedValue(undefined) } as any,
        {
          closeSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
        } as any,
        prisma,
        {
          syncDriverActiveOrders: jest.fn().mockResolvedValue(undefined),
        } as any,
      );
      await orderHandler.handleOrderCancelled(
        new OrderCancelledEvent(
          'ord-11',
          'ORD-011',
          'c-1',
          'u-c1',
          null,
          ['u-v1'],
          'd-1',
          'u-d1',
          'Changed mind',
          'u-c1',
        ),
      );
      expect(notificationsService.create).toHaveBeenCalledWith(
        expect.objectContaining({
          userId: 'u-c1',
          data: expect.objectContaining({
            status: 'CANCELLED',
            eventType: 'ORDER_CANCELLED',
          }),
        }),
      );
      expect(notificationsService.createMany).toHaveBeenCalledWith([
        expect.objectContaining({
          userId: 'u-v1',
          data: expect.objectContaining({
            status: 'CANCELLED',
            eventType: 'ORDER_CANCELLED',
          }),
        }),
        expect.objectContaining({
          userId: 'u-d1',
          data: expect.objectContaining({
            status: 'CANCELLED',
            eventType: 'ORDER_CANCELLED',
          }),
        }),
      ]);
    });

    it('skips DB/socket/push in create() for banned or soft-deleted recipients', async () => {
      const prisma: any = {
        user: {
          findUnique: jest
            .fn()
            .mockResolvedValueOnce({
              id: 'u-banned',
              isBanned: true,
              deletedAt: null,
              language: Language.EN,
              devices: [{ token: 'tok-ban', platform: DevicePlatform.ANDROID }],
              notificationSettings: null,
            })
            .mockResolvedValueOnce(null),
        },
        notification: { create: jest.fn() },
      };
      const pushService: any = { sendToDevices: jest.fn() };
      const socketService: any = { emitToUser: jest.fn() };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      const bannedRes = await service.create({
        userId: 'u-banned',
        title: 'Ignored',
        type: NotificationType.SYSTEM,
      });
      const missingRes = await service.create({
        userId: 'u-missing',
        title: 'Ignored',
        type: NotificationType.SYSTEM,
      });

      expect(bannedRes).toBeNull();
      expect(missingRes).toBeNull();
      expect(prisma.notification.create).not.toHaveBeenCalled();
      expect(socketService.emitToUser).not.toHaveBeenCalled();
      expect(pushService.sendToDevices).not.toHaveBeenCalled();
    });

    it('marks unread chat notifications read when ChatListener handles message read', async () => {
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const eventsQueue: any = { add: jest.fn().mockResolvedValue(undefined) };
      const listener = new ChatListener(socketService, eventsQueue);

      await listener.handleMessageRead(
        new ChatMessageReadEvent(
          'conv-42',
          'u-reader',
          ['u-reader', 'u-sender'],
          new Date(),
          'msg-9',
        ),
      );

      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-sender',
        SOCKET_EVENTS.CHAT_READ,
        expect.objectContaining({
          conversationId: 'conv-42',
          userId: 'u-reader',
        }),
      );
      expect(eventsQueue.add).toHaveBeenCalledWith(
        EVENT_JOBS.MARK_CHAT_NOTIFICATIONS_READ,
        { userId: 'u-reader', conversationId: 'conv-42' },
        expect.objectContaining({ attempts: 2 }),
      );

      const prisma: any = {
        notification: {
          findMany: jest
            .fn()
            .mockResolvedValue([
              { id: 'notif-chat-1' },
              { id: 'notif-chat-2' },
            ]),
          updateMany: jest.fn().mockResolvedValue({ count: 2 }),
        },
      };
      const notificationsService = new NotificationsService(
        prisma,
        {} as any,
        socketService,
      );
      const processor = new EventsProcessor(
        {} as any,
        {} as any,
        notificationsService,
        {} as any,
        {} as any,
      );

      const res = await processor.process({
        name: EVENT_JOBS.MARK_CHAT_NOTIFICATIONS_READ,
        data: { userId: 'u-reader', conversationId: 'conv-42' },
      } as any);

      expect(res).toEqual({ marked: 2 });
      expect(prisma.notification.findMany).toHaveBeenCalledWith({
        where: {
          userId: 'u-reader',
          type: NotificationType.CHAT_MESSAGE,
          isRead: false,
          data: { path: ['conversationId'], equals: 'conv-42' },
        },
        select: { id: true },
      });
      expect(socketService.emitToUser).toHaveBeenCalledWith(
        'u-reader',
        SOCKET_EVENTS.NOTIFICATION_READ,
        { ids: ['notif-chat-1', 'notif-chat-2'] },
      );
    });

    it('preserves 220-char chat previews, attaches orderNumber/mediaUrl/sentAt, and appends orderNumber to OS pushTitle', async () => {
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const eventsQueue: any = { add: jest.fn().mockResolvedValue(undefined) };
      const listener = new ChatListener(socketService, eventsQueue);
      const longMsg = 'A'.repeat(180);

      await listener.handleMessageSent(
        new ChatMessageSentEvent(
          'msg-long',
          'conv-ord',
          'u-sender',
          'Mona',
          'CUSTOMER',
          ['u-sender', 'u-driver'],
          longMsg,
          MessageType.IMAGE,
          'https://cdn.example.com/photo.jpg',
          null,
          new Date('2026-12-09T01:00:00Z'),
          'ORDER',
          null,
          'Customer Mona',
          'العميلة منى',
          'ord-1',
          'https://cdn.example.com/avatar.jpg',
          'OTL-1042',
        ),
      );

      expect(eventsQueue.add).toHaveBeenCalledWith(
        EVENT_JOBS.CHAT_NOTIFICATIONS,
        expect.objectContaining({
          dtos: expect.arrayContaining([
            expect.objectContaining({
              userId: 'u-driver',
              title: 'Customer Mona',
              titleAr: 'العميلة منى',
              body: longMsg,
              bodyAr: longMsg,
              data: expect.objectContaining({
                orderNumber: 'OTL-1042',
                messageType: MessageType.IMAGE,
                mediaUrl: 'https://cdn.example.com/photo.jpg',
                senderAvatar: 'https://cdn.example.com/avatar.jpg',
                sentAt: '2026-12-09T01:00:00.000Z',
              }),
            }),
          ]),
        }),
        expect.anything(),
      );

      const prisma: any = {
        notification: {
          create: jest.fn().mockResolvedValue({
            id: 'notif-rich-1',
            userId: 'u-driver',
            title: 'Customer Mona',
            titleAr: 'العميلة منى',
            body: longMsg,
            bodyAr: longMsg,
            type: NotificationType.CHAT_MESSAGE,
            data: { conversationId: 'conv-ord', orderNumber: 'OTL-1042' },
            isRead: false,
            createdAt: new Date(),
          }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-driver',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [{ token: 'tok-ios', platform: DevicePlatform.IOS }],
            notificationSettings: null,
          }),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      await service.create({
        userId: 'u-driver',
        title: 'Customer Mona',
        titleAr: 'العميلة منى',
        body: longMsg,
        bodyAr: longMsg,
        type: NotificationType.CHAT_MESSAGE,
        data: {
          conversationId: 'conv-ord',
          orderNumber: 'OTL-1042',
          mediaUrl: 'https://cdn.example.com/' + 'x'.repeat(3200),
          senderAvatar: 'https://cdn.example.com/avatar.jpg',
        },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-ios'],
        'Customer Mona • #OTL-1042',
        longMsg,
        expect.not.objectContaining({
          mediaUrl: expect.any(String),
        }),
        expect.objectContaining({ category: 'OTLOB_CHAT' }),
      );
    });

    it('routes OTLOB_ORDER as dataOnly on Android and enriches order status & listener notifications with store name and orderNumber', async () => {
      const socketService: any = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const prisma: any = {
        notification: {
          create: jest.fn().mockResolvedValue({
            id: 'notif-ord-1',
            userId: 'u-cust',
            title: 'Your order is being prepared',
            titleAr: 'جاري تحضير طلبك',
            body: 'Order ORD-1042 • Burger House',
            bodyAr: 'طلب ORD-1042 • برجر هاوس',
            type: NotificationType.ORDER_UPDATE,
            data: {
              kind: 'order',
              orderId: 'ord-1042',
              orderNumber: 'ORD-1042',
              status: OrderStatus.PREPARING,
            },
            isRead: false,
            createdAt: new Date(),
          }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-cust',
            isBanned: false,
            deletedAt: null,
            language: Language.EN,
            devices: [
              { token: 'tok-ord-and', platform: DevicePlatform.ANDROID },
              { token: 'tok-ord-ios', platform: DevicePlatform.IOS },
            ],
            notificationSettings: null,
          }),
        },
        order: {
          findUnique: jest.fn().mockResolvedValue({
            type: OrderType.STANDARD,
            customerId: 'c-1',
            customer: { userId: 'u-cust' },
            vendorFulfillments: [
              {
                vendorId: 'v-1',
                vendorBranchId: null,
                vendor: { storeName: 'Burger House', storeNameAr: 'برجر هاوس' },
              },
            ],
            deliveryGroups: [],
          }),
        },
        orderVendorFulfillment: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        vendorMember: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        orderDeliveryGroup: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        conversation: {
          findFirst: jest.fn().mockResolvedValue(null),
        },
      };
      const pushService: any = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const notificationsService = new NotificationsService(
        prisma,
        pushService,
        socketService,
      );

      await notificationsService.create({
        userId: 'u-cust',
        title: 'Your order is being prepared',
        titleAr: 'جاري تحضير طلبك',
        body: 'Order ORD-1042 • Burger House',
        bodyAr: 'طلب ORD-1042 • برجر هاوس',
        type: NotificationType.ORDER_UPDATE,
        collapseKey: 'order_ord-1042',
        tag: 'order_ord-1042',
        data: {
          kind: 'order',
          orderId: 'ord-1042',
          orderNumber: 'ORD-1042',
          status: OrderStatus.PREPARING,
        },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-ord-and'],
        'Your order is being prepared',
        'Order ORD-1042 • Burger House',
        expect.objectContaining({
          category: 'OTLOB_ORDER',
          orderNumber: 'ORD-1042',
          status: OrderStatus.PREPARING,
          lang: Language.EN,
        }),
        expect.objectContaining({
          category: 'OTLOB_ORDER',
          dataOnly: true,
        }),
      );
      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-ord-ios'],
        'Your order is being prepared',
        'Order ORD-1042 • Burger House',
        expect.objectContaining({
          category: 'OTLOB_ORDER',
          orderNumber: 'ORD-1042',
        }),
        expect.objectContaining({ category: 'OTLOB_ORDER' }),
      );
      const iosOrderOptions = pushService.sendToDevices.mock.calls[1][4];
      expect(iosOrderOptions.dataOnly).toBeUndefined();

      const captureNotif = {
        create: jest.fn().mockResolvedValue({}),
        createMany: jest.fn().mockResolvedValue([]),
      };
      const orderHandler = new OrderEventsHandler(
        socketService,
        captureNotif as any,
        { recordOrderCreated: jest.fn() } as any,
        {
          createSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
          closeSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
        } as any,
        prisma,
        { syncDriverActiveOrders: jest.fn().mockResolvedValue(undefined) } as any,
      );

      await orderHandler.handleOrderCreated(
        new OrderCreatedEvent(
          'ord-1042',
          'ORD-1042',
          'c-1',
          'u-cust',
          'v-1',
          ['u-v1'],
          150,
          'CASH',
          OrderType.STANDARD,
          1,
        ),
      );
      expect(captureNotif.createMany).toHaveBeenCalledWith(
        expect.arrayContaining([
          expect.objectContaining({
            userId: 'u-v1',
            data: expect.objectContaining({
              kind: 'order',
              orderNumber: 'ORD-1042',
              status: OrderStatus.PENDING,
              eventType: 'ORDER_NEW',
            }),
          }),
        ]),
      );

      captureNotif.createMany.mockClear();
      await orderHandler.handleOrderStatusChanged(
        new OrderStatusChangedEvent(
          'ord-1042',
          'ORD-1042',
          OrderStatus.ACCEPTED,
          OrderStatus.PREPARING,
          'c-1',
          'u-cust',
          'v-1',
          ['u-v1'],
        ),
      );
      expect(captureNotif.createMany).toHaveBeenCalledWith([
        expect.objectContaining({
          userId: 'u-cust',
          body: 'Order ORD-1042 • Burger House',
          bodyAr: 'طلب ORD-1042 • برجر هاوس',
          data: expect.objectContaining({
            orderNumber: 'ORD-1042',
            vendorName: 'Burger House',
            vendorNameAr: 'برجر هاوس',
            status: OrderStatus.PREPARING,
          }),
        }),
      ]);

      const queueAdd = jest.fn().mockResolvedValue(undefined);
      const orderListener = new OrderListener(
        socketService,
        { add: queueAdd } as any,
        {} as any,
        {} as any,
      );
      await orderListener.handleOrderFulfillmentDecided(
        new OrderFulfillmentDecidedEvent(
          'ord-1042',
          'ORD-1042',
          'c-1',
          'u-cust',
          'ff-1',
          'v-1',
          ['u-v1'],
          OrderVendorFulfillmentStatus.ACCEPTED,
          'u-v1',
          [],
          OrderStatus.LOOKING_FOR_DRIVER,
          2,
          1,
        ),
      );
      await orderListener.handleOrderVendorRejected(
        new OrderVendorRejectedEvent(
          'ord-1042',
          'ORD-1042',
          'c-1',
          'u-cust',
          'ff-1',
          'v-1',
          'Burger House',
          'برجر هاوس',
          'OUT_OF_STOCK',
          'Out of stock',
          'نفدت الكمية',
          ['Burger'],
          50,
          false,
          'u-v1',
        ),
      );
      expect(queueAdd).toHaveBeenNthCalledWith(
        1,
        EVENT_JOBS.NOTIFY,
        expect.objectContaining({
          dto: expect.objectContaining({
            data: expect.objectContaining({
              orderNumber: 'ORD-1042',
              type: 'FULFILLMENT_ACCEPTED',
            }),
          }),
        }),
      );
      expect(queueAdd).toHaveBeenNthCalledWith(
        2,
        EVENT_JOBS.NOTIFY,
        expect.objectContaining({
          dto: expect.objectContaining({
            data: expect.objectContaining({
              orderNumber: 'ORD-1042',
              type: 'VENDOR_PORTION_REJECTED',
              vendorName: 'Burger House',
              vendorNameAr: 'برجر هاوس',
            }),
          }),
        }),
      );
    });

    it('OrderListener.handleOrderSettled notifies customer of earned coins only when coinsEarned > 0', async () => {
      const queueAdd = jest.fn().mockResolvedValue(undefined);
      const orderListener = new OrderListener(
        { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
        { add: queueAdd } as any,
        {} as any,
        {} as any,
      );

      await orderListener.handleOrderSettled(
        new OrderSettledEvent(
          'ord-0',
          'ORD-0',
          null,
          'd-1',
          null,
          120,
          20,
          10,
          0,
          'u-cust-1',
          0,
        ),
      );
      expect(queueAdd).not.toHaveBeenCalled();

      await orderListener.handleOrderSettled(
        new OrderSettledEvent(
          'ord-99',
          'ORD-99',
          null,
          'd-1',
          null,
          250,
          25,
          10,
          0,
          'u-cust-1',
          35,
        ),
      );
      expect(queueAdd).toHaveBeenCalledTimes(1);
      expect(queueAdd).toHaveBeenCalledWith(
        EVENT_JOBS.NOTIFY,
        expect.objectContaining({
          dto: expect.objectContaining({
            userId: 'u-cust-1',
            type: NotificationType.PAYMENT,
            title: 'Coins Earned!',
            dedupeKey: 'order_coins_earned:ord-99:u-cust-1',
            data: {
              kind: 'coins',
              route: '/coin-history',
              orderId: 'ord-99',
              orderNumber: 'ORD-99',
              coinsEarned: '35',
            },
          }),
        }),
        expect.objectContaining({
          jobId: 'notify_order_coins_ord-99_u-cust-1',
        }),
      );
    });

    it('TicketsService.create & NotificationListener.handleTicketCreated notify assignee with clean ticket label', async () => {
      const eventEmitter: any = { emit: jest.fn() };
      const tx: any = {
        supportTicket: {
          create: jest.fn().mockResolvedValue({
            id: 'tkt-1',
            ticketNumber: '#A00042',
            subject: 'Missing item',
            category: 'PAYMENT',
            priority: 'HIGH',
          }),
          update: jest.fn().mockResolvedValue({
            id: 'tkt-1',
            ticketNumber: '#A00042',
            subject: 'Missing item',
            description: 'Soup was missing',
            status: 'OPEN',
            category: 'PAYMENT',
            subCategory: null,
            priority: 'HIGH',
            creatorId: 'u-cust-1',
            assigneeId: 'u-admin-1',
            orderId: null,
            vendorId: null,
            conversationId: 'conv-tkt-1',
            creator: { id: 'u-cust-1', name: 'Nada', avatar: null, role: 'CUSTOMER' },
            assignee: { id: 'u-admin-1', name: 'Admin', avatar: null, role: 'SUPER_ADMIN' },
            order: null,
            vendor: null,
            conversation: { id: 'conv-tkt-1', status: 'OPEN' },
            createdAt: new Date(),
            updatedAt: new Date(),
          }),
        },
        conversation: {
          create: jest.fn().mockResolvedValue({ id: 'conv-tkt-1' }),
        },
      };
      const prisma: any = {
        user: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ permissions: [], autoReplyMessage: null }),
          findFirst: jest.fn().mockResolvedValue({ id: 'u-admin-1' }),
        },
        supportTicket: { findFirst: jest.fn().mockResolvedValue(null) },
        $queryRaw: jest.fn().mockResolvedValue([{ nextval: BigInt(42) }]),
        $transaction: jest.fn(async (cb: (client: any) => Promise<any>) => cb(tx)),
      };

      const ticketsService = new TicketsService(
        prisma,
        eventEmitter,
        {} as any,
        {} as any,
      );

      await ticketsService.create(
        {
          sub: 'u-cust-1',
          sid: 's-1',
          role: Role.CUSTOMER,
          verified: true,
        },
        {
          subject: 'Missing item',
          description: 'Soup was missing',
          category: 'PAYMENT',
          priority: 'HIGH',
        } as any,
      );

      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.TICKET_CREATED,
        expect.objectContaining<Partial<TicketCreatedEvent>>({
          ticketId: 'tkt-1',
          ticketNumber: '#A00042',
          assigneeId: 'u-admin-1',
          creatorId: 'u-cust-1',
        }),
      );

      const emittedEvent = eventEmitter.emit.mock.calls.find(
        (c: unknown[]) => c[0] === EVENTS.TICKET_CREATED,
      )?.[1] as TicketCreatedEvent;

      const queueAdd = jest.fn().mockResolvedValue({});
      const listener = new NotificationListener({ add: queueAdd } as any);
      await listener.handleTicketCreated(emittedEvent);

      expect(queueAdd).toHaveBeenCalledWith(
        EVENT_JOBS.NOTIFY,
        {
          dto: expect.objectContaining({
            userId: 'u-admin-1',
            title: 'New Ticket #A00042',
            titleAr: 'تذكرة دعم جديدة #A00042',
            type: NotificationType.TICKET_UPDATE,
            data: expect.objectContaining({
              kind: 'ticket',
              type: 'TICKET_CREATED',
              ticketId: 'tkt-1',
              ticketNumber: '#A00042',
            }),
          }),
        },
        expect.objectContaining({
          jobId: expect.stringMatching(/^ticket_created_tkt-1_u-admin-1_\d+$/),
        }),
      );
    });

    it('DriverListener.handleDriverApproved enqueues localized SYSTEM notification for driver', async () => {
      const queueAdd = jest.fn().mockResolvedValue({});
      const listener = new DriverListener(
        {} as any,
        { add: queueAdd } as any,
      );

      await listener.handleDriverApproved(
        new DriverApprovedEvent('drv-new', 'u-drv-new', 'admin-1'),
      );

      expect(queueAdd).toHaveBeenCalledWith(EVENT_JOBS.NOTIFY, {
        dto: expect.objectContaining({
          userId: 'u-drv-new',
          type: NotificationType.SYSTEM,
          title: 'Account Approved!',
          titleAr: 'تمت الموافقة على حسابك!',
          data: expect.objectContaining({
            kind: 'driver_status',
            type: 'DRIVER_APPROVED',
            driverId: 'drv-new',
          }),
        }),
      });
    });

    it('TicketsService.list allows DRIVER_MANAGER to list assigned tickets and update notifies new assignee', async () => {
      const findMany = jest.fn().mockResolvedValue([]);
      const eventEmitter: any = { emit: jest.fn() };
      const tx: any = {
        supportTicket: {
          update: jest.fn().mockResolvedValue({
            id: 'tkt-2',
            ticketNumber: '#A00043',
            subject: 'Late delivery',
            description: null,
            status: 'OPEN',
            category: 'DELIVERY',
            subCategory: null,
            priority: 'HIGH',
            creatorId: 'u-cust-1',
            assigneeId: 'u-mgr-2',
            orderId: null,
            vendorId: null,
            conversationId: 'conv-tkt-2',
            creator: { id: 'u-cust-1', name: 'Cust', avatar: null, role: 'CUSTOMER' },
            assignee: { id: 'u-mgr-2', name: 'Mgr 2', avatar: null, role: 'DRIVER_MANAGER' },
            order: null,
            vendor: null,
            conversation: { id: 'conv-tkt-2', status: 'OPEN' },
            createdAt: new Date(),
            updatedAt: new Date(),
          }),
        },
        conversation: {
          update: jest.fn().mockResolvedValue({}),
        },
        conversationParticipant: {
          findUnique: jest.fn().mockResolvedValue(null),
          create: jest.fn().mockResolvedValue({}),
        },
      };
      const prisma: any = {
        user: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ role: Role.SUPER_ADMIN, permissions: [] }),
        },
        supportTicket: {
          findMany,
          count: jest.fn().mockResolvedValue(0),
          groupBy: jest.fn().mockResolvedValue([]),
          findUnique: jest.fn().mockResolvedValue({
            id: 'tkt-2',
            ticketNumber: '#A00043',
            status: 'OPEN',
            category: 'DELIVERY',
            creatorId: 'u-cust-1',
            assigneeId: 'u-mgr-1',
            vendorId: null,
            conversationId: 'conv-tkt-2',
          }),
        },
        $transaction: jest.fn(async (cb: (client: any) => Promise<any>) => cb(tx)),
      };

      const ticketsService = new TicketsService(
        prisma,
        eventEmitter,
        {} as any,
        {} as any,
      );

      await ticketsService.list(
        { sub: 'u-mgr-1', sid: 's-m', role: Role.DRIVER_MANAGER, verified: true },
        {} as any,
      );
      expect(findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            OR: [{ creatorId: 'u-mgr-1' }, { assigneeId: 'u-mgr-1' }],
          }),
        }),
      );

      await ticketsService.update(
        { sub: 'u-super', sid: 's-a', role: Role.SUPER_ADMIN, verified: true },
        'tkt-2',
        { assigneeId: 'u-mgr-2' } as any,
      );
      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.TICKET_CREATED,
        expect.objectContaining<Partial<TicketCreatedEvent>>({
          ticketId: 'tkt-2',
          assigneeId: 'u-mgr-2',
        }),
      );
    });
  });
});
