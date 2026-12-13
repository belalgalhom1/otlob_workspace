import { BadRequestException } from '@nestjs/common';
import {
  DeliveryGroupStatus,
  OrderStatus,
  OrderType,
  PaymentMethod,
  Role,
} from '@prisma/client';
import { DispatchLifecycleService } from '../dispatch/dispatch-lifecycle.service';
import { DeliveryGroupTransitionService } from './transitions/delivery-group-transition.service';
import { EVENTS } from '../../common/events/event-names';

describe('Mobile wallet pay-on-arrival ("استقبال التحويل أثناء الاستلام")', () => {
  describe('DispatchLifecycleService.resolveAcceptanceStatuses', () => {
    const lifecycle = new DispatchLifecycleService(
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
      {} as any,
    );

    it('advances MOBILE_WALLET without upfront normally to DRIVER_ASSIGNED instead of PENDING_PAYMENT', () => {
      const res = (lifecycle as any).resolveAcceptanceStatuses(
        {
          status: OrderStatus.LOOKING_FOR_DRIVER,
          paymentMethod: PaymentMethod.MOBILE_WALLET,
          paymentStatus: 'PENDING',
          upfrontAmount: 0,
          vendorFulfillments: [],
        },
        { id: 'grp-1', status: DeliveryGroupStatus.LOOKING_FOR_DRIVER },
      );

      expect(res.nextGroupStatus).toBe(DeliveryGroupStatus.DRIVER_ASSIGNED);
      expect(res.nextOrderStatus).toBe(OrderStatus.DRIVER_ASSIGNED);
    });

    it('keeps high-value COD orders with upfrontAmount > 0 in PENDING_PAYMENT before pickup', () => {
      const res = (lifecycle as any).resolveAcceptanceStatuses(
        {
          status: OrderStatus.LOOKING_FOR_DRIVER,
          paymentMethod: PaymentMethod.CASH_ON_DELIVERY,
          paymentStatus: 'PENDING',
          upfrontAmount: 150,
          vendorFulfillments: [],
        },
        { id: 'grp-1', status: DeliveryGroupStatus.LOOKING_FOR_DRIVER },
      );

      expect(res.nextGroupStatus).toBe(DeliveryGroupStatus.PENDING_PAYMENT);
      expect(res.nextOrderStatus).toBe(OrderStatus.PENDING_PAYMENT);
    });
  });

  describe('DeliveryGroupTransitionService.advanceGroupByDriver', () => {
    const driverActor: any = { sub: 'u-drv-1', role: Role.DRIVER };

    function makeTransitionService(orderStatus: OrderStatus, paymentMethod: PaymentMethod, paymentStatus: string, upfrontAmount: number, groupStatusAfterUpdate?: DeliveryGroupStatus) {
      const eventEmitter: any = { emit: jest.fn() };
      const prisma: any = {
        orderDeliveryGroup: {
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
          findMany: jest.fn().mockResolvedValue([
            {
              id: 'grp-1',
              sequence: 1,
              status: groupStatusAfterUpdate ?? DeliveryGroupStatus.PICKED_UP,
              isPaymentCollector: true,
              primaryDriverId: 'drv-1',
              assistDriverId: null,
            },
          ]),
        },
        orderVendorFulfillment: {
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        orderDeliveryGroupItem: {
          findMany: jest.fn().mockResolvedValue([]),
        },
        orderStatusEvent: {
          findFirst: jest.fn().mockResolvedValue(null),
          create: jest.fn().mockResolvedValue({}),
        },
        order: {
          findUnique: jest.fn().mockResolvedValue({
            type: OrderType.STANDARD,
            status: orderStatus,
            revision: 3,
            customerId: 'cust-1',
            paymentMethod,
            upfrontAmount,
            paymentStatus,
            customer: { userId: 'u-cust-1' },
            vendorFulfillments: [{ vendorId: 'v-1' }],
          }),
        },
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-drv-1',
            name: 'Driver 1',
            role: Role.DRIVER,
            avatar: null,
          }),
        },
        driver: {
          findUnique: jest.fn().mockResolvedValue({ tier: 'SILVER' }),
        },
      };

      const ordersRepo: any = {
        updateStatus: jest.fn().mockResolvedValue({ revision: 4 }),
        findById: jest.fn().mockResolvedValue({ id: 'ord-1', status: orderStatus }),
        freeDriver: jest.fn().mockResolvedValue(undefined),
        getOrderVendorUserIds: jest.fn().mockResolvedValue(['u-v1']),
      };

      const svc = new DeliveryGroupTransitionService(
        prisma,
        ordersRepo,
        eventEmitter,
      );
      return { svc, prisma, ordersRepo, eventEmitter };
    }

    it('allows pickup on unpaid MOBILE_WALLET (no upfront), blocks DELIVERED, and allows PICKED_UP -> PENDING_PAYMENT on arrival', async () => {
      // 1. Pickup succeeds while paymentStatus is PENDING
      const pickupSetup = makeTransitionService(
        OrderStatus.READY_FOR_PICKUP,
        PaymentMethod.MOBILE_WALLET,
        'PENDING',
        0,
        DeliveryGroupStatus.PICKED_UP,
      );
      await expect(
        pickupSetup.svc.advanceGroupByDriver(
          driverActor,
          {
            id: 'ord-1',
            orderNumber: 'OTL-1',
            type: OrderType.STANDARD,
            status: OrderStatus.READY_FOR_PICKUP,
            paymentMethod: PaymentMethod.MOBILE_WALLET,
            paymentStatus: 'PENDING',
            upfrontAmount: 0,
            vendorFulfillments: [],
          },
          'drv-1',
          [
            {
              id: 'grp-1',
              sequence: 1,
              status: DeliveryGroupStatus.READY_FOR_PICKUP,
              isPaymentCollector: true,
              primaryDriverId: 'drv-1',
              pickupImageUrl: 'https://cdn/pickup.jpg',
              deliveryImageUrl: null,
            },
          ],
          { status: OrderStatus.PICKED_UP } as any,
        ),
      ).resolves.toBeDefined();

      // 2. Direct DELIVERED is blocked while MOBILE_WALLET paymentStatus != COMPLETED
      const deliverBlockedSetup = makeTransitionService(
        OrderStatus.PICKED_UP,
        PaymentMethod.MOBILE_WALLET,
        'PENDING',
        0,
        DeliveryGroupStatus.DELIVERED,
      );
      await expect(
        deliverBlockedSetup.svc.advanceGroupByDriver(
          driverActor,
          {
            id: 'ord-1',
            orderNumber: 'OTL-1',
            type: OrderType.STANDARD,
            status: OrderStatus.PICKED_UP,
            paymentMethod: PaymentMethod.MOBILE_WALLET,
            paymentStatus: 'PENDING',
            upfrontAmount: 0,
            vendorFulfillments: [],
          },
          'drv-1',
          [
            {
              id: 'grp-1',
              sequence: 1,
              status: DeliveryGroupStatus.PICKED_UP,
              isPaymentCollector: true,
              primaryDriverId: 'drv-1',
              pickupImageUrl: 'https://cdn/pickup.jpg',
              deliveryImageUrl: 'https://cdn/delivery.jpg',
            },
          ],
          { status: OrderStatus.DELIVERED } as any,
        ),
      ).rejects.toThrow(BadRequestException);

      // 3. Driver taps "I Have Arrived" -> PICKED_UP -> PENDING_PAYMENT advances aggregate order and notifies customer
      const arrivalSetup = makeTransitionService(
        OrderStatus.PICKED_UP,
        PaymentMethod.MOBILE_WALLET,
        'PENDING',
        0,
        DeliveryGroupStatus.PENDING_PAYMENT,
      );
      await arrivalSetup.svc.advanceGroupByDriver(
        driverActor,
        {
          id: 'ord-1',
          orderNumber: 'OTL-1',
          type: OrderType.STANDARD,
          status: OrderStatus.PICKED_UP,
          paymentMethod: PaymentMethod.MOBILE_WALLET,
          paymentStatus: 'PENDING',
          upfrontAmount: 0,
          vendorFulfillments: [],
        },
        'drv-1',
        [
          {
            id: 'grp-1',
            sequence: 1,
            status: DeliveryGroupStatus.PICKED_UP,
            isPaymentCollector: true,
            primaryDriverId: 'drv-1',
            pickupImageUrl: 'https://cdn/pickup.jpg',
            deliveryImageUrl: null,
          },
        ],
        { status: OrderStatus.PENDING_PAYMENT } as any,
      );
      expect(arrivalSetup.ordersRepo.updateStatus).toHaveBeenCalledWith(
        'ord-1',
        OrderStatus.PENDING_PAYMENT,
        'u-drv-1',
        expect.any(String),
        expect.any(Object),
        OrderStatus.PICKED_UP,
      );
      expect(arrivalSetup.eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.ORDER_STATUS_CHANGED,
        expect.objectContaining({
          oldStatus: OrderStatus.PICKED_UP,
          newStatus: OrderStatus.PENDING_PAYMENT,
        }),
      );
    });

    it('still blocks pickup on unpaid high-value COD order with upfrontAmount > 0', async () => {
      const upfrontSetup = makeTransitionService(
        OrderStatus.PENDING_PAYMENT,
        PaymentMethod.CASH_ON_DELIVERY,
        'PENDING',
        120,
        DeliveryGroupStatus.PICKED_UP,
      );
      await expect(
        upfrontSetup.svc.advanceGroupByDriver(
          driverActor,
          {
            id: 'ord-upfront-1',
            orderNumber: 'OTL-UP-1',
            type: OrderType.STANDARD,
            status: OrderStatus.PENDING_PAYMENT,
            paymentMethod: PaymentMethod.CASH_ON_DELIVERY,
            paymentStatus: 'PENDING',
            upfrontAmount: 120,
            vendorFulfillments: [],
          },
          'drv-1',
          [
            {
              id: 'grp-1',
              sequence: 1,
              status: DeliveryGroupStatus.PENDING_PAYMENT,
              isPaymentCollector: true,
              primaryDriverId: 'drv-1',
              pickupImageUrl: 'https://cdn/pickup.jpg',
              deliveryImageUrl: null,
            },
          ],
          { status: OrderStatus.PICKED_UP } as any,
        ),
      ).rejects.toThrow(BadRequestException);
    });
  });
});
