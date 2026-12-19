import { BadRequestException } from '@nestjs/common';
import {
  OrderStatus,
  OrderVendorFulfillmentStatus,
  PaymentMethod,
  Role,
} from '@prisma/client';
import { OrderErrors } from '../../common/constants/response.constants';
import { EVENTS } from '../../common/events/event-names';
import { OrderVendorDecisionService } from './order-vendor-decision.service';

describe('OrderVendorDecisionService.editFulfillmentItems', () => {
  const actor = {
    sub: 'vendor-user-1',
    role: Role.VENDOR_MEMBER,
    email: 'v@otlob.test',
  } as any;

  function buildHarness(overrides?: {
    fulfillmentStatus?: OrderVendorFulfillmentStatus;
    pickedUpAt?: Date | null;
    isContracted?: boolean;
    commissionRate?: number;
    paymentMethod?: PaymentMethod;
    paymentStatus?: string;
    orderStatus?: OrderStatus;
    orderSubtotal?: number;
    orderServiceFee?: number;
    orderTax?: number;
    orderDeliveryFee?: number;
    orderDiscount?: number;
    orderGrandTotal?: number;
    existingItems?: any[];
    catalogProduct?: any;
  }) {
    const existingItems = overrides?.existingItems ?? [
      {
        id: 'item-1',
        orderId: 'order-1',
        fulfillmentId: 'ful-1',
        productId: 'prod-1',
        variantId: null,
        productName: 'Chicken Burger',
        variantName: null,
        unitPrice: 100,
        baseUnitPrice: 100,
        quantity: 2,
        totalPrice: 200,
        selectedUnit: 'package',
        rejectedAt: null,
        product: {
          hasVariants: false,
          tracksStock: true,
          sellByStrip: false,
          stripsPerPackage: null,
        },
        variant: null,
      },
      {
        id: 'item-2',
        orderId: 'order-1',
        fulfillmentId: 'ful-1',
        productId: 'prod-2',
        variantId: null,
        productName: 'Pepsi',
        variantName: null,
        unitPrice: 25,
        baseUnitPrice: 25,
        quantity: 2,
        totalPrice: 50,
        selectedUnit: 'package',
        rejectedAt: null,
        product: {
          hasVariants: false,
          tracksStock: true,
          sellByStrip: false,
          stripsPerPackage: null,
        },
        variant: null,
      },
    ];

    const updatedItems: any[] = [];
    const createdItems: any[] = [];
    let updatedOrderData: any = null;
    let updatedFulfillmentData: any = null;
    const statusEvents: any[] = [];

    const fulfillmentRow = {
      id: 'ful-1',
      orderId: 'order-1',
      vendorId: 'vendor-1',
      vendorBranchId: 'branch-1',
      status:
        overrides?.fulfillmentStatus ?? OrderVendorFulfillmentStatus.ACCEPTED,
      pickedUpAt: overrides?.pickedUpAt ?? null,
      subtotal: overrides?.orderSubtotal ?? 250,
      commissionRate: overrides?.commissionRate ?? 10,
      isContracted: overrides?.isContracted ?? false,
    };

    const orderRow = {
      id: 'order-1',
      orderNumber: 'OTL-1001',
      status: overrides?.orderStatus ?? OrderStatus.PREPARING,
      customerId: 'cust-1',
      customer: { userId: 'cust-user-1' },
      subtotal: overrides?.orderSubtotal ?? 250,
      deliveryFee: overrides?.orderDeliveryFee ?? 30,
      driverBonusFee: 0,
      serviceFee: overrides?.orderServiceFee ?? 25,
      tax: overrides?.orderTax ?? 0,
      discount: overrides?.orderDiscount ?? 0,
      coinsUsed: 0,
      coinsEarned: 0,
      grandTotal: overrides?.orderGrandTotal ?? 305,
      upfrontAmount: 0,
      paymentMethod: overrides?.paymentMethod ?? PaymentMethod.CASH_ON_DELIVERY,
      paymentStatus: overrides?.paymentStatus ?? 'PENDING',
      revision: 3,
      deliveryGroups: [
        { primaryDriver: { userId: 'driver-user-1' }, assistDriver: null },
      ],
      _count: { vendorFulfillments: 1 },
    };

    const stockService = {
      restoreForItems: jest.fn().mockResolvedValue(undefined),
      decrementForItems: jest.fn().mockResolvedValue(undefined),
    };

    const tx = {
      $executeRaw: jest.fn().mockResolvedValue(1),
      orderVendorFulfillment: {
        findUnique: jest.fn().mockResolvedValue(fulfillmentRow),
        update: jest.fn().mockImplementation(async ({ data }: any) => {
          updatedFulfillmentData = data;
          return { ...fulfillmentRow, ...data };
        }),
      },
      order: {
        findUnique: jest.fn().mockResolvedValue(orderRow),
        update: jest.fn().mockImplementation(async ({ data }: any) => {
          updatedOrderData = data;
          return { revision: orderRow.revision + 1 };
        }),
      },
      orderItem: {
        findMany: jest.fn().mockResolvedValue(existingItems),
        update: jest.fn().mockImplementation(async ({ where, data }: any) => {
          updatedItems.push({ id: where.id, data });
          return { id: where.id, ...data };
        }),
        create: jest.fn().mockImplementation(async ({ data }: any) => {
          createdItems.push(data);
          return { id: `new-item-${createdItems.length}`, ...data };
        }),
      },
      orderStatusEvent: {
        create: jest.fn().mockImplementation(async ({ data }: any) => {
          statusEvents.push(data);
          return data;
        }),
      },
      customerCoinTransaction: {
        aggregate: jest.fn().mockResolvedValue({ _sum: { amount: 0 } }),
      },
    };

    const prisma: any = {
      orderVendorFulfillment: {
        findUnique: jest.fn().mockResolvedValue(fulfillmentRow),
      },
      vendorMember: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'vm-1',
          branchId: 'branch-1',
          role: 'STAFF',
        }),
      },
      user: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'vendor-user-1',
          name: 'Store Staff',
          role: Role.VENDOR_MEMBER,
          permissions: [],
        }),
      },
      vendor: {
        findUnique: jest.fn().mockResolvedValue({
          storeName: 'Otlob Grill',
          storeNameAr: 'مشويات أطلب',
          isContracted: overrides?.isContracted ?? false,
        }),
      },
      product: {
        findFirst: jest.fn().mockResolvedValue(
          overrides?.catalogProduct ?? {
            id: 'prod-3',
            vendorId: 'vendor-1',
            name: '7Up',
            basePrice: 30,
            isActive: true,
            hasVariants: true,
            tracksStock: true,
            sellByStrip: false,
            stripsPerPackage: null,
            variants: [
              {
                id: 'var-large',
                name: 'Large',
                basePrice: 35,
                tracksStock: true,
                optionGroups: [],
              },
            ],
            optionGroups: [
              {
                id: 'grp-ice',
                name: 'Extras',
                isRequired: false,
                minSelect: 0,
                maxSelect: 2,
                options: [
                  {
                    id: 'opt-lemon',
                    name: 'Fresh Lemon',
                    priceAdded: 5,
                  },
                ],
              },
            ],
            offers: [],
          },
        ),
      },
      $transaction: jest.fn().mockImplementation(async (cb: any) => cb(tx)),
    };

    const ordersRepository: any = {
      getVendorUserIds: jest.fn().mockResolvedValue(['vendor-user-1']),
      findById: jest
        .fn()
        .mockImplementation(async (id: string) => ({ id, ...updatedOrderData })),
    };

    const eventEmitter: any = { emit: jest.fn() };
    const conversationsService: any = {
      createSystemOrderConversation: jest
        .fn()
        .mockResolvedValue({ id: 'conv-order-1' }),
    };
    const messagesService: any = {
      sendSystemMessage: jest.fn().mockResolvedValue({ id: 'sys-msg-1' }),
    };

    const service = new OrderVendorDecisionService(
      prisma,
      ordersRepository,
      {} as any,
      {
        getSettings: jest.fn().mockResolvedValue({
          coinValue: 1,
          amountSpentPerCoin: 10,
          driverBonusPaidByCustomer: false,
        }),
      } as any,
      eventEmitter,
      undefined,
      undefined,
      stockService as any,
      { canManageOrders: jest.fn().mockResolvedValue(false) } as any,
      undefined,
      undefined,
      conversationsService,
      messagesService,
    );

    return {
      service,
      stockService,
      eventEmitter,
      conversationsService,
      messagesService,
      updatedItems,
      createdItems,
      getUpdatedOrder: () => updatedOrderData,
      getUpdatedFulfillment: () => updatedFulfillmentData,
      statusEvents,
    };
  }

  it('updates quantity, replaces an unavailable item with a variant+option substitute, adjusts stock, recomputes totals, posts chat summary, and emits event', async () => {
    const h = buildHarness();

    await h.service.editFulfillmentItems(actor, 'ful-1', {
      updateItems: [{ orderItemId: 'item-1', quantity: 3 }], // +100 EGP
      replaceItems: [
        {
          orderItemId: 'item-2', // -50 EGP (2x25)
          replacement: {
            productId: 'prod-3',
            variantId: 'var-large', // 35 EGP
            optionIds: ['opt-lemon'], // +5 EGP => 40 EGP unit
            quantity: 2, // +80 EGP
          },
        },
      ],
      note: 'Pepsi was out of stock, replaced with Large 7Up with lemon',
      notifyInChat: true,
    });

    // Fulfillment subtotal: 250 + 100 - 50 + 80 = 380 EGP
    expect(h.getUpdatedFulfillment()).toEqual({ subtotal: 380 });
    // Uncontracted 10% commission: old 25 -> new 38 (+13)
    // Grand total: 380 (subtotal) + 30 (delivery) + 38 (serviceFee) = 448 EGP
    expect(h.getUpdatedOrder()).toMatchObject({
      subtotal: 380,
      serviceFee: 38,
      grandTotal: 448,
      coinsEarned: 44,
    });

    // Old Pepsi marked rejectedAt; item-1 updated to qty 3
    expect(h.updatedItems).toEqual(
      expect.arrayContaining([
        { id: 'item-1', data: { quantity: 3, totalPrice: 300 } },
        expect.objectContaining({
          id: 'item-2',
          data: { rejectedAt: expect.any(Date) },
        }),
      ]),
    );
    // New substitute item created with variant & option
    expect(h.createdItems).toHaveLength(1);
    expect(h.createdItems[0]).toMatchObject({
      productId: 'prod-3',
      variantId: 'var-large',
      productName: '7Up',
      variantName: 'Large',
      baseUnitPrice: 35,
      unitPrice: 40,
      quantity: 2,
      totalPrice: 80,
    });

    // Stock restored for old Pepsi (qty 2) and decremented for +1 Burger & 2 Large 7Up
    expect(h.stockService.restoreForItems).toHaveBeenCalledTimes(1);
    expect(h.stockService.decrementForItems).toHaveBeenCalledTimes(1);

    // Order chat summary posted
    expect(
      h.conversationsService.createSystemOrderConversation,
    ).toHaveBeenCalledWith('order-1');
    expect(h.messagesService.sendSystemMessage).toHaveBeenCalledWith(
      'conv-order-1',
      expect.stringContaining('استبدال Pepsi بـ 7Up (Large)'),
      expect.objectContaining({
        kind: 'ORDER_ITEMS_MODIFIED',
        oldGrandTotal: 305,
        newGrandTotal: 448,
      }),
    );

    // Event emitted
    expect(h.eventEmitter.emit).toHaveBeenCalledWith(
      EVENTS.ORDER_ITEMS_MODIFIED,
      expect.objectContaining({
        orderId: 'order-1',
        fulfillmentId: 'ful-1',
        oldGrandTotal: 305,
        newGrandTotal: 448,
      }),
    );
  });

  it('rejects removing every active item on a fulfillment', async () => {
    const h = buildHarness();

    await expect(
      h.service.editFulfillmentItems(actor, 'ful-1', {
        removeItemIds: ['item-1', 'item-2'],
      }),
    ).rejects.toThrow(
      new BadRequestException(OrderErrors.CANNOT_REMOVE_ALL_ORDER_ITEMS),
    );
  });

  it('blocks increasing grandTotal on an already-PAID prepaid order, while allowing reductions', async () => {
    const hIncrease = buildHarness({
      paymentMethod: PaymentMethod.MOBILE_WALLET,
      paymentStatus: 'PAID',
    });

    await expect(
      hIncrease.service.editFulfillmentItems(actor, 'ful-1', {
        addItems: [{ customName: 'Extra Fries', customPrice: 40, quantity: 1 }],
      }),
    ).rejects.toThrow(
      new BadRequestException(OrderErrors.CANNOT_INCREASE_PREPAID_ORDER_TOTAL),
    );

    const hDecrease = buildHarness({
      paymentMethod: PaymentMethod.MOBILE_WALLET,
      paymentStatus: 'PAID',
    });
    await hDecrease.service.editFulfillmentItems(actor, 'ful-1', {
      removeItemIds: ['item-2'],
      notifyInChat: false,
    });
    expect(hDecrease.getUpdatedOrder().subtotal).toBe(200);
    // Refund obligation event logged
    expect(
      hDecrease.statusEvents.some((e) =>
        String(e.note).includes('Refund obligation'),
      ),
    ).toBe(true);
  });

  it('blocks edits once the fulfillment has been picked up', async () => {
    const h = buildHarness({
      fulfillmentStatus: OrderVendorFulfillmentStatus.PICKED_UP,
      pickedUpAt: new Date(),
    });

    await expect(
      h.service.editFulfillmentItems(actor, 'ful-1', {
        updateItems: [{ orderItemId: 'item-1', quantity: 1 }],
      }),
    ).rejects.toThrow(
      new BadRequestException(OrderErrors.ORDER_ITEMS_NOT_EDITABLE),
    );
  });
});
