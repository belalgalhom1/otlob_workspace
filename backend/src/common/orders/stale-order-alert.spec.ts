import {
  DeliveryGroupStatus,
  NotificationType,
  OrderStatus,
  OrderType,
  Role,
} from '@prisma/client';
import {
  DEFAULT_STALE_ORDER_ALERT_INTERVAL_MINS,
  StaleOrderAlertService,
} from './stale-order-alert.service';
import { OrdersProcessor } from '../../features/orders/orders.processor';
import { DispatchProcessor } from '../../features/dispatch/dispatch.processor';
import { DispatchLifecycleService } from '../../features/dispatch/dispatch-lifecycle.service';
import { OrderEventsHandler } from '../../features/events/order-events.handler';
import { OrderListener } from '../listeners/order.listener';
import {
  OrderCancelledEvent,
  OrderPaymentStatusChangedEvent,
  OrderStatusChangedEvent,
} from '../events';
import {
  CRON_JOBS,
  EVENT_JOBS,
  ORDER_JOBS,
} from '../../infrastructure/queue/queues.constants';

describe('StaleOrderAlertService & No-Auto-Cancel Order Policy', () => {
  it('defaults interval to 5 min, throttles per order/reason in Redis, and notifies all active SUPER_ADMINs', async () => {
    const store = new Map<string, string>();
    const redis: any = {
      setNX: jest.fn().mockImplementation(async (key: string, val: string) => {
        if (store.has(key)) return false;
        store.set(key, val);
        return true;
      }),
    };
    const prisma: any = {
      user: {
        findMany: jest
          .fn()
          .mockResolvedValue([{ id: 'super-1' }, { id: 'super-2' }]),
      },
    };
    const eventsQueue: any = {
      add: jest.fn().mockResolvedValue(undefined),
    };

    const service = new StaleOrderAlertService(prisma, redis, eventsQueue);
    expect(service.resolveIntervalMins(undefined)).toBe(
      DEFAULT_STALE_ORDER_ALERT_INTERVAL_MINS,
    );
    expect(service.resolveIntervalMins(10)).toBe(10);

    const first = await service.alertOrderIfDue({
      orderId: 'ord-100',
      orderNumber: 'OTL-100',
      reason: 'PENDING_VENDOR',
      referenceTime: new Date(Date.now() - 8 * 60_000),
      intervalMins: 5,
    });

    expect(first).toEqual({ alerted: true, recipientCount: 2 });
    expect(redis.setNX).toHaveBeenCalledWith(
      'stale_order_alert:ord-100:PENDING_VENDOR',
      expect.any(String),
      300,
    );
    expect(prisma.user.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          role: Role.SUPER_ADMIN,
          isBanned: false,
          deletedAt: null,
        }),
      }),
    );
    expect(eventsQueue.add).toHaveBeenCalledTimes(2);
    expect(eventsQueue.add).toHaveBeenCalledWith(
      EVENT_JOBS.NOTIFY,
      expect.objectContaining({
        dto: expect.objectContaining({
          userId: 'super-1',
          type: NotificationType.ORDER_UPDATE,
          titleAr: 'تنبيه طلب معلق #OTL-100',
          data: expect.objectContaining({
            kind: 'stale_order_alert',
            alertReason: 'PENDING_VENDOR',
            orderId: 'ord-100',
            orderNumber: 'OTL-100',
            intervalMins: '5',
          }),
        }),
      }),
      expect.any(Object),
    );

    // Second run within the 5-minute TTL window is throttled
    const second = await service.alertOrderIfDue({
      orderId: 'ord-100',
      orderNumber: 'OTL-100',
      reason: 'PENDING_VENDOR',
      referenceTime: new Date(Date.now() - 9 * 60_000),
      intervalMins: 5,
    });
    expect(second).toEqual({ alerted: false, recipientCount: 0 });
    expect(eventsQueue.add).toHaveBeenCalledTimes(2);

    // Simulate TTL expiry after 5 minutes -> sends the next recurring reminder
    store.delete('stale_order_alert:ord-100:PENDING_VENDOR');
    const third = await service.alertOrderIfDue({
      orderId: 'ord-100',
      orderNumber: 'OTL-100',
      reason: 'PENDING_VENDOR',
      referenceTime: new Date(Date.now() - 13 * 60_000),
      intervalMins: 5,
    });
    expect(third).toEqual({ alerted: true, recipientCount: 2 });
    expect(eventsQueue.add).toHaveBeenCalledTimes(4);
  });

  it('OrdersProcessor never auto-cancels pending/driverless/unpaid orders and alerts Super Admins instead', async () => {
    const cancelOrder = jest.fn();
    const vendorReject = jest.fn();
    const alertOrderIfDue = jest
      .fn()
      .mockResolvedValue({ alerted: true, recipientCount: 1 });
    const staleOrderAlertService: any = {
      resolveIntervalMins: jest.fn((v: number | undefined) => v ?? 5),
      alertOrderIfDue,
    };

    const staleCreated = new Date(Date.now() - 12 * 60_000);
    const orderFindMany = jest
      .fn()
      // handleAutoCancelPendingOrders: 1) pendingVendorOrders, 2) awaitingDriverOrders
      .mockResolvedValueOnce([
        { id: 'ord-pend', orderNumber: 'OTL-P1', createdAt: staleCreated },
      ])
      .mockResolvedValueOnce([
        {
          id: 'ord-drv',
          orderNumber: 'OTL-D1',
          createdAt: staleCreated,
          updatedAt: staleCreated,
        },
      ])
      // handleStuckOrderMonitor: 1) stuckOrders, 2) stuckPaymentOrders
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([
        {
          id: 'ord-pay',
          orderNumber: 'OTL-M1',
          createdAt: staleCreated,
          updatedAt: staleCreated,
        },
      ]);

    const prisma: any = {
      order: { findMany: orderFindMany },
    };

    const processor = new OrdersProcessor(
      { cancelOrder } as any,
      { reject: vendorReject } as any,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          staleOrderAlertIntervalMins: 7,
          mobileWalletTimeoutMins: 15,
          driverSearchMaxAttempts: 5,
        }),
      } as any,
      prisma,
      {} as any,
      { add: jest.fn() } as any,
      { add: jest.fn() } as any,
      { relayPending: jest.fn() } as any,
      staleOrderAlertService,
    );

    await processor.process({ name: CRON_JOBS.AUTO_CANCEL_PENDING } as any);
    await processor.process({ name: CRON_JOBS.STUCK_ORDER_MONITOR } as any);

    expect(cancelOrder).not.toHaveBeenCalled();
    expect(vendorReject).not.toHaveBeenCalled();

    expect(alertOrderIfDue).toHaveBeenCalledWith(
      expect.objectContaining({
        orderId: 'ord-pend',
        reason: 'PENDING_VENDOR',
        intervalMins: 7,
      }),
    );
    expect(alertOrderIfDue).toHaveBeenCalledWith(
      expect.objectContaining({
        orderId: 'ord-drv',
        reason: 'NO_DRIVER_FOUND',
        intervalMins: 7,
      }),
    );
    expect(alertOrderIfDue).toHaveBeenCalledWith(
      expect.objectContaining({
        orderId: 'ord-pay',
        reason: 'PENDING_PAYMENT',
        intervalMins: 7,
      }),
    );
  });

  it('StaleOrderAlertService skips NO_DRIVER_FOUND when a driver was manually assigned or accepted', async () => {
    const redis: any = { setNX: jest.fn().mockResolvedValue(true) };
    const eventsQueue: any = { add: jest.fn().mockResolvedValue(undefined) };
    const prisma: any = {
      order: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'ord-assigned',
          status: OrderStatus.DRIVER_ASSIGNED,
          paymentStatus: 'PENDING',
          deletedAt: null,
          vendorFulfillments: [{ status: 'ACCEPTED' }],
          deliveryGroups: [
            {
              status: DeliveryGroupStatus.DRIVER_ASSIGNED,
              primaryDriverId: 'drv-manual-1',
            },
          ],
        }),
      },
      user: { findMany: jest.fn().mockResolvedValue([{ id: 'super-1' }]) },
    };

    const service = new StaleOrderAlertService(prisma, redis, eventsQueue);
    const res = await service.alertOrderIfDue({
      orderId: 'ord-assigned',
      orderNumber: 'ORD-000043',
      reason: 'NO_DRIVER_FOUND',
      intervalMins: 5,
    });

    expect(res).toEqual({ alerted: false, recipientCount: 0 });
    expect(redis.setNX).not.toHaveBeenCalled();
    expect(eventsQueue.add).not.toHaveBeenCalled();
  });

  it('DispatchProcessor skips delayed retry waves without alerting Super Admins after manual assign or driver accept', async () => {
    const attemptDispatch = jest.fn();
    const alertOrderIfDue = jest.fn();
    const publishPhase = jest.fn();
    const deleteDispatchState = jest.fn().mockResolvedValue(undefined);

    const processor = new DispatchProcessor(
      { attemptDispatch } as any,
      { deleteDispatchState } as any,
      { transitionAcceptedOrderToSearching: jest.fn() } as any,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          driverSearchMaxAttempts: 5,
          staleOrderAlertIntervalMins: 5,
        }),
      } as any,
      {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-1',
            status: OrderStatus.DRIVER_ASSIGNED,
            createdAt: new Date(Date.now() - 10 * 60_000),
            updatedAt: new Date(),
          }),
        },
        orderDeliveryGroup: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'grp-1',
            orderId: 'ord-1',
            status: DeliveryGroupStatus.DRIVER_ASSIGNED,
            primaryDriverId: 'drv-1',
          }),
        },
      } as any,
      {} as any,
      { add: jest.fn() } as any,
      { publishPhase } as any,
      {
        resolveIntervalMins: jest.fn().mockReturnValue(5),
        alertOrderIfDue,
      } as any,
    );

    // Delayed wave within maxAttempts
    const resWithin = await processor.process({
      id: 'dispatch-wave-grp-1-3',
      name: ORDER_JOBS.DISPATCH,
      data: {
        orderId: 'ord-1',
        orderNumber: 'ORD-000043',
        attempt: 3,
        deliveryGroupId: 'grp-1',
      },
    } as any);
    expect(resWithin).toMatchObject({ skipped: true, alreadyAssigned: true });

    // Delayed final wave beyond maxAttempts
    const resExhausted = await processor.process({
      id: 'dispatch-wave-grp-1-6',
      name: ORDER_JOBS.DISPATCH,
      data: {
        orderId: 'ord-1',
        orderNumber: 'ORD-000043',
        attempt: 6,
        deliveryGroupId: 'grp-1',
      },
    } as any);
    expect(resExhausted).toMatchObject({ skipped: true, alreadyAssigned: true });

    expect(attemptDispatch).not.toHaveBeenCalled();
    expect(alertOrderIfDue).not.toHaveBeenCalled();
    expect(publishPhase).not.toHaveBeenCalled();
    expect(deleteDispatchState).toHaveBeenCalledWith('grp-1');
  });

  it('DispatchLifecycleService.cancelActiveDispatch purges queued delayed wave jobs even when no broadcast is active', async () => {
    const removeDelayedJob = jest.fn().mockResolvedValue(undefined);
    const dispatchQueue: any = {
      getJob: jest.fn().mockImplementation(async (jobId: string) => {
        if (jobId === 'dispatch-wave-grp-1-4') {
          return {
            getState: jest.fn().mockResolvedValue('delayed'),
            remove: removeDelayedJob,
          };
        }
        return null;
      }),
    };
    const deleteDispatchState = jest.fn().mockResolvedValue(undefined);
    const lifecycle = new DispatchLifecycleService(
      {
        getActiveClaim: jest.fn().mockResolvedValue(null),
        readDispatchState: jest
          .fn()
          .mockResolvedValue({ attempt: 4, excludeDriverIds: [] }),
        deleteDispatchState,
      } as any,
      {} as any,
      { emit: jest.fn() } as any,
      {
        order: {
          findUnique: jest.fn().mockResolvedValue({
            status: OrderStatus.DRIVER_ASSIGNED,
          }),
        },
        orderDeliveryGroup: {
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'grp-1',
              primaryDriverId: 'drv-1',
              status: DeliveryGroupStatus.DRIVER_ASSIGNED,
            },
          ]),
        },
      } as any,
      {} as any,
      dispatchQueue,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    await lifecycle.cancelActiveDispatch('ord-1');

    expect(removeDelayedJob).toHaveBeenCalledTimes(1);
    expect(deleteDispatchState).toHaveBeenCalledWith('grp-1');
  });

  it('OrderEventsHandler sends push alerts on manual driver assign, reassignment, STANDARD PENDING_PAYMENT, and order cancellation', async () => {
    const notifications = {
      create: jest.fn().mockResolvedValue({}),
      createMany: jest.fn().mockResolvedValue([]),
    };
    const prisma: any = {
      order: {
        findUnique: jest.fn().mockResolvedValue({
          type: OrderType.STANDARD,
          customerId: 'cust-1',
          customer: { userId: 'u-cust' },
          vendorFulfillments: [{ vendorId: 'v-1', vendorBranchId: null }],
          deliveryGroups: [
            {
              status: DeliveryGroupStatus.DRIVER_ASSIGNED,
              primaryDriverId: 'drv-2',
              assistDriverId: null,
              primaryDriver: { userId: 'u-drv-2' },
              assistDriver: null,
            },
          ],
        }),
      },
      vendorMember: {
        findMany: jest.fn().mockResolvedValue([{ userId: 'u-vendor' }]),
      },
      orderDeliveryGroup: {
        findMany: jest.fn().mockResolvedValue([
          {
            orderId: 'ord-pay-1',
            status: DeliveryGroupStatus.PREPARING,
            primaryDriverId: 'drv-2',
            assistDriverId: null,
            primaryDriver: { userId: 'u-drv-2' },
            assistDriver: null,
            order: { customerId: 'cust-1', customer: { userId: 'u-cust' } },
          },
        ]),
      },
      driver: {
        findUnique: jest.fn().mockResolvedValue({ userId: 'u-drv-1' }),
        findMany: jest.fn().mockResolvedValue([{ userId: 'u-drv-2' }]),
      },
      orderVendorFulfillment: {
        findMany: jest.fn().mockResolvedValue([{ vendorId: 'v-1' }]),
      },
    };
    const handler = new OrderEventsHandler(
      { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
      notifications as any,
      { recordCancellation: jest.fn().mockResolvedValue(undefined) } as any,
      {
        addParticipantToOrderConversation: jest
          .fn()
          .mockResolvedValue(undefined),
        syncOrderDriverParticipants: jest.fn().mockResolvedValue(undefined),
        closeSystemOrderConversation: jest.fn().mockResolvedValue(undefined),
      } as any,
      prisma,
      { syncDriverActiveOrders: jest.fn().mockResolvedValue(undefined) } as any,
    );

    // 1) Manual driver assignment on STANDARD PENDING_PAYMENT notifies BOTH customer and driver
    await handler.handleOrderStatusChanged(
      new OrderStatusChangedEvent(
        'ord-pay-1',
        'ORD-000101',
        OrderStatus.LOOKING_FOR_DRIVER,
        OrderStatus.PENDING_PAYMENT,
        'cust-1',
        'u-cust',
        'v-1',
        ['u-vendor'],
        'drv-2',
        'u-drv-2',
        'u-admin',
        'Driver manually assigned by admin. Awaiting mobile wallet payment.',
        3,
      ),
    );
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u-cust',
        title: 'Driver assigned! Complete payment to confirm your order',
      }),
    );
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u-drv-2',
        title: 'Order Assigned to You',
        data: expect.objectContaining({ eventType: 'DRIVER_MANUALLY_ASSIGNED' }),
      }),
    );

    notifications.create.mockClear();

    // 2) Manual driver reassignment while PREPARING notifies customer, new driver, and previous driver
    await handler.handleOrderStatusChanged(
      new OrderStatusChangedEvent(
        'ord-pay-1',
        'ORD-000101',
        OrderStatus.PREPARING,
        OrderStatus.PREPARING,
        'cust-1',
        'u-cust',
        'v-1',
        ['u-vendor'],
        'drv-2',
        'u-drv-2',
        'u-admin',
        'Driver manually assigned by admin.',
        4,
        undefined,
        'drv-1',
      ),
    );
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u-cust',
        title: 'A new driver has been assigned to your order',
      }),
    );
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u-drv-2',
        title: 'Order Assigned to You',
      }),
    );
    expect(notifications.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u-drv-1',
        title: 'Order Reassigned',
      }),
    );

    notifications.create.mockClear();
    notifications.createMany.mockClear();

    // 3) Cancellation by customer notifies assigned driver and vendor as well
    await handler.handleOrderCancelled(
      new OrderCancelledEvent(
        'ord-pay-1',
        'ORD-000101',
        'cust-1',
        'u-cust',
        'v-1',
        ['u-vendor'],
        'drv-2',
        'u-drv-2',
        'Changed my mind',
        'u-cust',
        ['drv-2'],
        5,
        'Customer',
        'العميل',
        'CUSTOMER',
        null,
      ),
    );
    expect(notifications.createMany).toHaveBeenCalledWith(
      expect.arrayContaining([
        expect.objectContaining({
          userId: 'u-drv-2',
          title: 'Order Cancelled',
        }),
        expect.objectContaining({
          userId: 'u-vendor',
          title: 'Order Cancelled',
        }),
      ]),
    );
  });

  it('OrderListener.handleOrderPaymentStatusChanged notifies driver on PAID and customer on DENIED without duplicating COMPLETED', () => {
    const eventsQueue = { add: jest.fn().mockResolvedValue(undefined) };
    const listener = new OrderListener(
      { emitToUser: jest.fn().mockResolvedValue(undefined) } as any,
      eventsQueue as any,
      {} as any,
      {} as any,
    );

    listener.handleOrderPaymentStatusChanged(
      new OrderPaymentStatusChangedEvent(
        'ord-1',
        'ORD-000101',
        'PAID',
        'u-cust',
        'u-drv',
        ['u-vendor'],
        'Customer marked order as paid.',
        ['u-drv'],
      ),
    );
    expect(eventsQueue.add).toHaveBeenCalledWith(
      EVENT_JOBS.NOTIFY,
      expect.objectContaining({
        dto: expect.objectContaining({
          userId: 'u-drv',
          title: 'Payment Receipt Submitted',
          type: NotificationType.PAYMENT,
        }),
      }),
    );

    eventsQueue.add.mockClear();

    listener.handleOrderPaymentStatusChanged(
      new OrderPaymentStatusChangedEvent(
        'ord-1',
        'ORD-000101',
        'PENDING',
        'u-cust',
        'u-drv',
        ['u-vendor'],
        'Driver denied payment. Please send again.',
        ['u-drv'],
      ),
    );
    expect(eventsQueue.add).toHaveBeenCalledWith(
      EVENT_JOBS.NOTIFY,
      expect.objectContaining({
        dto: expect.objectContaining({
          userId: 'u-cust',
          title: 'Payment Not Confirmed',
          type: NotificationType.PAYMENT,
        }),
      }),
    );

    eventsQueue.add.mockClear();

    listener.handleOrderPaymentStatusChanged(
      new OrderPaymentStatusChangedEvent(
        'ord-1',
        'ORD-000101',
        'COMPLETED',
        'u-cust',
        'u-drv',
        ['u-vendor'],
        'Driver confirmed payment received.',
        ['u-drv'],
      ),
    );
    expect(eventsQueue.add).not.toHaveBeenCalled();
  });
});
