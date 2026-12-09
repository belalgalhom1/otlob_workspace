import {
  Language,
  NotificationType,
  OrderStatus,
  OrderType,
} from '@prisma/client';
import { NotificationsService } from './notifications.service';
import { AnnouncementAudience } from './dto/dispatch-announcement.dto';
import { ShiftListener } from '../../common/listeners/shift.listener';
import { DriverAssistListener } from '../../common/listeners/driver-assist.listener';
import { OrderEventsHandler } from '../events/order-events.handler';
import {
  DriverAssistAssignedEvent,
  DriverAssistCustomerDecidedEvent,
  OrderCancelledEvent,
  OrderStatusChangedEvent,
  ShiftReminderEvent,
} from '../../common/events';

describe('Notification Translations & Bilingual Dispatch', () => {
  describe('NotificationsService bilingual resolution', () => {
    function buildService(language: Language) {
      const prisma: any = {
        notification: {
          create: jest.fn(async ({ data }) => ({
            id: 'notif-1',
            ...data,
            createdAt: new Date(),
          })),
          createMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'user-1',
            isBanned: false,
            deletedAt: null,
            language,
            devices: [{ token: 'fcm-token-1' }],
            notificationSettings: null,
          }),
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'user-1',
              language,
              devices: [{ token: 'fcm-token-1' }],
              notificationSettings: null,
            },
          ]),
        },
      };
      const pushService = {
        sendToDevices: jest.fn().mockResolvedValue(undefined),
      };
      const socketService = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const service = new NotificationsService(
        prisma,
        pushService as any,
        socketService as any,
      );
      return { service, prisma, pushService, socketService };
    }

    it('sends Arabic push copy for AR users and attaches bilingual data fields', async () => {
      const { service, pushService } = buildService(Language.AR);

      await service.create({
        userId: 'user-1',
        title: 'New Order Received',
        titleAr: 'طلب جديد',
        body: 'Order #ORD-1 — 120 EGP',
        bodyAr: 'طلب #ORD-1 — 120 جنيه',
        type: NotificationType.ORDER_UPDATE,
        data: { orderId: 'order-1' },
      });

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['fcm-token-1'],
        'طلب جديد',
        'طلب #ORD-1 — 120 جنيه',
        expect.objectContaining({
          orderId: 'order-1',
          title: 'New Order Received',
          titleAr: 'طلب جديد',
          body: 'Order #ORD-1 — 120 EGP',
          bodyAr: 'طلب #ORD-1 — 120 جنيه',
        }),
      );
    });

    it('falls back to English when titleAr/bodyAr are blank whitespace for AR users', async () => {
      const { service, pushService } = buildService(Language.AR);

      await service.createMany([
        {
          userId: 'user-1',
          title: 'System Update',
          titleAr: '   ',
          body: 'Maintenance complete',
          bodyAr: '',
          type: NotificationType.SYSTEM,
        },
      ]);

      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['fcm-token-1'],
        'System Update',
        'Maintenance complete',
        expect.objectContaining({
          title: 'System Update',
          body: 'Maintenance complete',
        }),
      );
    });

    it('batches localized AR & EN announcement deliveries with opt-out filtering', async () => {
      const { service, prisma, pushService } = buildService(Language.AR);
      prisma.user.findMany.mockResolvedValueOnce([
        {
          id: 'cust-ar',
          language: Language.AR,
          devices: [{ token: 'tok-ar' }],
          notificationSettings: {
            pushEnabled: true,
            orderUpdates: true,
            chatMessages: true,
            promotions: true,
            system: true,
            ticketUpdates: true,
            paymentUpdates: true,
          },
        },
        {
          id: 'cust-en',
          language: Language.EN,
          devices: [{ token: 'tok-en' }],
          notificationSettings: null,
        },
        {
          id: 'cust-muted',
          language: Language.AR,
          devices: [{ token: 'tok-muted' }],
          notificationSettings: {
            pushEnabled: true,
            orderUpdates: true,
            chatMessages: true,
            promotions: false,
            system: true,
            ticketUpdates: true,
            paymentUpdates: true,
          },
        },
      ]);

      await service.dispatchAnnouncement({
        audience: AnnouncementAudience.CUSTOMERS,
        title: 'Weekend Offer',
        titleAr: 'عرض نهاية الأسبوع',
        body: 'Free delivery today',
        bodyAr: 'توصيل مجاني اليوم',
        type: NotificationType.ANNOUNCEMENT,
      } as any);

      expect(prisma.notification.createMany).toHaveBeenCalledTimes(1);
      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-ar'],
        'عرض نهاية الأسبوع',
        'توصيل مجاني اليوم',
        expect.objectContaining({
          title: 'Weekend Offer',
          titleAr: 'عرض نهاية الأسبوع',
          body: 'Free delivery today',
          bodyAr: 'توصيل مجاني اليوم',
        }),
      );
      expect(pushService.sendToDevices).toHaveBeenCalledWith(
        ['tok-en'],
        'Weekend Offer',
        'Free delivery today',
        expect.objectContaining({
          title: 'Weekend Offer',
          titleAr: 'عرض نهاية الأسبوع',
          body: 'Free delivery today',
          bodyAr: 'توصيل مجاني اليوم',
        }),
      );
      expect(pushService.sendToDevices).not.toHaveBeenCalledWith(
        expect.arrayContaining(['tok-muted']),
        expect.anything(),
        expect.anything(),
        expect.anything(),
      );
    });
  });

  describe('ShiftListener.handleShiftReminder', () => {
    it('formats human-readable zone names in EN and AR instead of raw zone UUID', async () => {
      const eventsQueue = { add: jest.fn().mockResolvedValue(undefined) };
      const listener = new ShiftListener(eventsQueue as any);

      await listener.handleShiftReminder(
        new ShiftReminderEvent(
          'driver-u1',
          'shift-1',
          '11111111-2222-3333-4444-555555555555',
          'Nasr City',
          'مدينة نصر',
        ),
      );

      expect(eventsQueue.add).toHaveBeenCalledTimes(1);
      const { dto } = eventsQueue.add.mock.calls[0][1];
      expect(dto.body).toContain('Nasr City');
      expect(dto.body).not.toContain('11111111');
      expect(dto.bodyAr).toContain('مدينة نصر');
      expect(dto.bodyAr).not.toContain('11111111');
    });

    it('falls back to localized zone label when zoneName is absent', async () => {
      const eventsQueue = { add: jest.fn().mockResolvedValue(undefined) };
      const listener = new ShiftListener(eventsQueue as any);

      await listener.handleShiftReminder(
        new ShiftReminderEvent('driver-u1', 'shift-2', 'uuid-zone-id'),
      );

      const { dto } = eventsQueue.add.mock.calls[0][1];
      expect(dto.body).toContain('your assigned zone');
      expect(dto.bodyAr).toContain('منطقتك المحددة');
      expect(dto.bodyAr).not.toContain('uuid-zone-id');
    });
  });

  describe('DriverAssistListener copy', () => {
    it('includes currency in EN/AR assist fee and uses distinct titleAr/bodyAr on decline', async () => {
      const eventsQueue = { add: jest.fn().mockResolvedValue(undefined) };
      const socketService = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const listener = new DriverAssistListener(
        eventsQueue as any,
        socketService as any,
      );

      await listener.handleAssistAssigned(
        new DriverAssistAssignedEvent(
          'req-1',
          'order-1',
          'ORD-9',
          'dg-1',
          25,
          'cust-u1',
          'drv-u1',
          'drv-u2',
        ),
      );

      const custCall = eventsQueue.add.mock.calls.find(
        (c) => c[1]?.dto?.userId === 'cust-u1',
      );
      expect(custCall[1].dto.body).toContain('25 EGP');
      expect(custCall[1].dto.bodyAr).toContain('25 ج.م');

      eventsQueue.add.mockClear();
      await listener.handleCustomerDecided(
        new DriverAssistCustomerDecidedEvent(
          'order-1',
          'dg-1',
          false,
          25,
          'drv-u1',
          'drv-u2',
        ),
      );

      const declinedDto = eventsQueue.add.mock.calls[0][1].dto;
      expect(declinedDto.titleAr).toBe('تم رفض التوصيل بمساعدة');
      expect(declinedDto.bodyAr).toBe('رفض العميل طلب التوصيل بمساعدة.');
      expect(declinedDto.titleAr).not.toBe(declinedDto.bodyAr);
    });
  });

  describe('OrderEventsHandler Arabic grammar & cancellation localization', () => {
    function buildHandler(orderType: OrderType = OrderType.STANDARD) {
      const prisma: any = {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            type: orderType,
            customerId: 'cust-1',
            customer: { userId: 'cust-u1' },
            vendorFulfillments: [],
            deliveryGroups: [],
          }),
        },
        orderDeliveryGroup: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        orderVendorFulfillment: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        driver: {
          findUnique: jest.fn().mockResolvedValue({ userId: 'prev-drv-u1' }),
          findMany: jest.fn().mockResolvedValue([]),
        },
        conversation: {
          findFirst: jest.fn().mockResolvedValue(null),
        },
      };
      const socketService = {
        emitToUser: jest.fn().mockResolvedValue(undefined),
      };
      const notificationsService = {
        create: jest.fn().mockResolvedValue(undefined),
        createMany: jest.fn().mockResolvedValue(undefined),
      };
      const statisticsService = {
        recordCancellation: jest.fn().mockResolvedValue(undefined),
      };
      const conversationsService = {
        ensureSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
        closeSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
      };
      const driverTracking = {
        syncDriverActiveOrders: jest.fn().mockResolvedValue(undefined),
        setDriverActiveOrder: jest.fn().mockResolvedValue(undefined),
        clearDriverActiveOrder: jest.fn().mockResolvedValue(undefined),
      };
      const handler = new OrderEventsHandler(
        socketService as any,
        notificationsService as any,
        statisticsService as any,
        conversationsService as any,
        prisma,
        driverTracking as any,
      );
      return { handler, notificationsService };
    }

    it('uses natural Arabic definite articles for manual assignment and reassignment', async () => {
      const { handler, notificationsService } = buildHandler(OrderType.RIDE);

      await handler.handleOrderStatusChanged(
        new OrderStatusChangedEvent(
          'order-1',
          'ORD-55',
          OrderStatus.DRIVER_ASSIGNED,
          OrderStatus.DRIVER_ASSIGNED,
          'cust-1',
          'cust-u1',
          null,
          [],
          'drv-2',
          'drv-u2',
          'admin-u1',
          'Driver manually assigned by admin',
          3,
          undefined,
          'drv-1',
        ),
      );

      const batched = notificationsService.createMany.mock.calls.flatMap(
        (c: any[]) => c[0] as any[],
      );
      const customerNotif = batched.find((n) => n.userId === 'cust-u1');
      expect(customerNotif.title).toBe(
        'A new driver has been assigned to your ride',
      );
      expect(customerNotif.titleAr).toBe('تم تعيين سائق جديد لرحلتك');

      const newDriverNotif = batched.find((n) => n.userId === 'drv-u2');
      expect(newDriverNotif.bodyAr).toBe(
        'تم تعيينك للرحلة ORD-55. افتح التطبيق للبدء.',
      );

      const prevDriverNotif = batched.find((n) => n.userId === 'prev-drv-u1');
      expect(prevDriverNotif.title).toBe('Ride Reassigned');
      expect(prevDriverNotif.titleAr).toBe('تم إعادة تعيين الرحلة');
      expect(prevDriverNotif.bodyAr).toBe(
        'تم تحويل الرحلة ORD-55 إلى سائق آخر.',
      );
    });

    it('falls back actorAr to المستخدم and translates known system cancel reasons', async () => {
      const { handler, notificationsService } = buildHandler(
        OrderType.STANDARD,
      );

      await handler.handleOrderCancelled(
        new OrderCancelledEvent(
          'order-2',
          'ORD-77',
          'cust-1',
          'cust-u1',
          null,
          [],
          null,
          null,
          'All vendors rejected their portions',
          null,
          [],
          4,
          null,
          null,
          null,
          null,
        ),
      );

      const customerNotif = notificationsService.create.mock.calls[0][0];
      expect(customerNotif.body).toBe(
        'Canceled by User: All vendors rejected their portions',
      );
      expect(customerNotif.bodyAr).toBe(
        'تم الإلغاء بواسطة المستخدم: رفضت جميع المتاجر الطلب',
      );
    });
  });
});
