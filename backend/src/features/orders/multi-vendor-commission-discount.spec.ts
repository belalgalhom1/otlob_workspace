import { Role } from '@prisma/client';
import { OrderEarningsCalculator } from '../../common/orders/order-earnings.calculator';
import { allocateMultiVendorDiscountAcrossGroups } from '../../common/orders/order-financials.helper';
import { ceilMoneyWholeEgp } from '../../common/orders/money.helper';
import { DeliveryFeeCalculator } from '../platform-settings/delivery-fee.calculator';
import { OrderRoleProjector } from './projections/order-role.projector';
import { OrderSettlementService } from './order-settlement.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';

describe('Customer ceil whole-EGP rounding & exact 2-decimal internal piaster splits', () => {
  const settings = {
    deliveryCommissionRate: 20,
    driverManagerCommissionRate: 10,
    multiVendorDeliveryCommissionRate: 20,
    multiVendorDriverManagerCommissionRate: 10,
    multiVendorDeliveryDiscountPercent: 10,
    multiVendorDriverPercentage: 70,
    goldTierBonusPerOrder: 0,
    bronzeTierDeductionAmount: 0,
    bronzeSupervisorDeductionAmount: 0,
    driverBonusPaidByCustomer: true,
    maxNegativeDriverBalance: 500,
    driverSettlementThreshold: 500,
    defaultTaxRate: 0,
  };

  it('rounds ANY fractional piaster UP to the next whole EGP for customer-facing prices (e.g. 1.10 -> 2)', () => {
    expect(ceilMoneyWholeEgp(1.1)).toBe(2);
    expect(ceilMoneyWholeEgp(1.01)).toBe(2);
    expect(ceilMoneyWholeEgp(1.0)).toBe(1);
    expect(ceilMoneyWholeEgp(42.1)).toBe(43);
    expect(ceilMoneyWholeEgp(45.0)).toBe(45);

    const feeCalc = new DeliveryFeeCalculator();
    const bd = feeCalc.calculateCustomerDeliveryBreakdown(
      {
        baseDeliveryFee: 1,
        pricePerKm: 1,
        minOrderKm: 0,
        minDistanceFixedPrice: 0,
        minDeliveryFee: 0,
        maxDeliveryFee: 0,
        goldTierBonusPerOrder: 0,
      } as any,
      { distanceKm: 0.1, isStandardOrder: true },
    );
    // 1 + 0.1 * 1 = 1.10 EGP -> rounds UP to 2 EGP for customer
    expect(bd.baseFee).toBe(2);
    expect(bd.totalFee).toBe(2);
  });

  it('splits remaining 45 EGP (after 10% customer discount on 50 EGP) to exact piasters: 31.50 driver (70%), 4.50 manager (10%), 9.00 platform (20%)', () => {
    const calc = new OrderEarningsCalculator();
    const bd = calc.calculateDriverEarningsBreakdown(45, settings, {
      isMultiVendor: true,
      isStacked: false,
      driverTier: 'SILVER',
      goldSurcharge: 0,
      multiVendorDiscountAmount: 5,
    });

    expect(bd.grossBaseDeliveryFee).toBe(50);
    expect(bd.multiVendorDiscountAmount).toBe(5);
    expect(bd.baseDeliveryFee).toBe(45);
    expect(bd.baseEarnings).toBe(31.5); // 70% of 45
    expect(bd.supervisorShareAmount).toBe(4.5); // 10% of 45
    expect(bd.platformShareAmount).toBe(9); // 20% of 45 (31.5 + 4.5 + 9 = 45.00)
    expect(bd.netEarnings).toBe(31.5);
  });

  it('allocates order multi-vendor discount strictly to bundled groups (2+ stops)', () => {
    const map = allocateMultiVendorDiscountAcrossGroups({
      groups: [
        { id: 'g-bundled', deliveryFee: 45, activeFulfillmentCount: 2 },
        { id: 'g-single', deliveryFee: 25, activeFulfillmentCount: 1 },
      ],
      totalDiscountAmount: 5,
    });

    expect(map.get('g-bundled')).toBe(5);
    expect(map.get('g-single')).toBe(0);
  });

  it('projects exact 50 gross / -5 discount (10%) / 45 net / 31.50 driver / 4.50 manager / 9.00 platform + decimal vendor commission (12.50)', async () => {
    const earnings = new OrderEarningsCalculator();
    const platformSettingsMock: any = {
      getSettings: jest.fn().mockResolvedValue(settings),
    };
    const prismaMock: any = {
      driver: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'drv-1',
          tier: 'SILVER',
        }),
      },
      vendorMember: {
        findMany: jest.fn().mockResolvedValue([]),
      },
    };
    const authMock: any = {
      canManageOrders: jest.fn(async (_sub: string, role: Role) =>
        role === Role.SUPER_ADMIN || role === Role.ADMIN,
      ),
    };
    const projector = new OrderRoleProjector(
      prismaMock,
      platformSettingsMock,
      authMock,
      earnings,
    );

    const order: any = {
      id: 'ord-mv-50',
      orderNumber: 'OTL-MV-50',
      type: 'STANDARD',
      status: 'DELIVERED',
      isMultiVendor: true,
      subtotal: 225,
      deliveryFee: 45,
      multiVendorDeliveryDiscountPercent: 10,
      multiVendorDeliveryDiscountAmount: 5,
      goldSurchargeAmount: 0,
      driverBonusFee: 0,
      serviceFee: 0,
      tax: 0,
      discount: 0,
      upfrontAmount: 0,
      grandTotal: 270,
      paymentMethod: 'CASH_ON_DELIVERY',
      deliveryCommissionRate: 20,
      vendorFulfillments: [
        {
          id: 'ff-1',
          vendorId: 'v-1',
          vendorBranchId: 'b-1',
          status: 'DELIVERED',
          subtotal: 125, // 10% commission = 12.50 EGP, net payout = 112.50 EGP
          commissionRate: 10,
          isContracted: true,
          vendor: { id: 'v-1', storeName: 'Store A', storeNameAr: 'متجر أ', isContracted: true },
          vendorBranch: { id: 'b-1', name: 'Branch A', isContracted: true },
        },
        {
          id: 'ff-2',
          vendorId: 'v-2',
          vendorBranchId: 'b-2',
          status: 'DELIVERED',
          subtotal: 100, // 10% commission = 10.00 EGP, net payout = 90.00 EGP
          commissionRate: 10,
          isContracted: true,
          vendor: { id: 'v-2', storeName: 'Store B', storeNameAr: 'متجر ب', isContracted: true },
          vendorBranch: { id: 'b-2', name: 'Branch B', isContracted: true },
        },
      ],
      deliveryGroups: [
        {
          id: 'grp-1',
          sequence: 1,
          status: 'DELIVERED',
          deliveryFee: 45,
          goldSurchargeAmount: 0,
          distanceKm: 5,
          isStacked: false,
          isPaymentCollector: true,
          primaryDriverId: 'drv-1',
          primaryDriverTierSnapshot: 'SILVER',
          primaryDriver: {
            id: 'drv-1',
            tier: 'SILVER',
            managerAssignment: { managerId: 'mgr-1' },
          },
          items: [
            { fulfillmentId: 'ff-1', sequence: 1 },
            { fulfillmentId: 'ff-2', sequence: 2 },
          ],
        },
      ],
      items: [],
    };

    const superAdminView = await projector.projectOrderForRole(
      order,
      { sub: 'admin-1', role: Role.SUPER_ADMIN } as any,
      undefined,
      { canManage: true, settings },
    );
    expect(superAdminView.deliveryFeeBeforeDiscount).toBe(50);
    expect(superAdminView.multiVendorDeliveryDiscountPercent).toBe(10);
    expect(superAdminView.multiVendorDeliveryDiscountAmount).toBe(5);
    expect(superAdminView.deliveryFee).toBe(45);
    expect(superAdminView.driverEarnings).toBe(31.5);
    expect(superAdminView.driverManagerCommission).toBe(4.5);
    expect(superAdminView.platformDeliveryProfit).toBe(9);
    expect(superAdminView.financials.storePayments[0].commissionAmount).toBe(12.5);
    expect(superAdminView.financials.storePayments[0].cashToPay).toBe(112.5);

    const driverView = await projector.projectOrderForRole(
      order,
      { sub: 'drv-user-1', role: Role.DRIVER } as any,
      undefined,
      { canManage: false, driverId: 'drv-1', driverTier: 'SILVER', settings },
    );
    expect(driverView.driverEarnings).toBe(31.5);
    expect(driverView.deliveryFee).toBe(45);
    expect(driverView.deliveryFeeBeforeDiscount).toBe(50);
    expect(driverView.multiVendorDeliveryDiscountPercent).toBe(10);
    expect(driverView.multiVendorDeliveryDiscountAmount).toBe(5);
  });

  it('settles exact 31.50 driver / 4.50 manager / 9.00 platform delivery + 12.50 vendor commission in OrderSettlementService', async () => {
    const prismaMock: any = {
      order: {
        findUnique: jest.fn().mockResolvedValue({
          settledAt: null,
          status: 'DELIVERED',
          multiVendorDeliveryDiscountAmount: 5,
          multiVendorDeliveryDiscountPercent: 10,
        }),
      },
      orderVendorFulfillment: {
        findMany: jest.fn().mockResolvedValue([
          { id: 'ff-1', vendorId: 'v-1', subtotal: 125, commissionRate: 10, isContracted: true },
          { id: 'ff-2', vendorId: 'v-2', subtotal: 100, commissionRate: 10, isContracted: true },
        ]),
      },
      orderDeliveryGroup: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'grp-1',
            sequence: 1,
            deliveryFee: 45,
            goldSurchargeAmount: 0,
            distanceKm: 5,
            primaryDriverId: 'drv-1',
            primaryDriverShiftId: null,
            primaryDriverTierSnapshot: 'SILVER',
            deliveredAt: new Date(),
            assistDriverId: null,
            assistDriverShiftId: null,
            assistCustomerApproved: null,
            isStacked: false,
            isPaymentCollector: true,
            items: [{ fulfillmentId: 'ff-1' }, { fulfillmentId: 'ff-2' }],
          },
        ]),
      },
      driver: {
        findMany: jest.fn().mockResolvedValue([{ id: 'drv-1', tier: 'SILVER' }]),
      },
      driverManagerAssignment: {
        findUnique: jest.fn().mockResolvedValue({
          driverManagerId: 'mgr-1',
        }),
      },
      driverManager: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'mgr-1',
          isActive: true,
        }),
      },
      driverManagerZone: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
    };

    const platformSettingsMock: any = {
      getSettings: jest.fn().mockResolvedValue(settings),
    };
    const settlement = new OrderSettlementService(
      prismaMock,
      platformSettingsMock,
      { emit: jest.fn() } as any,
      { add: jest.fn() } as any,
      new OrderEarningsCalculator(platformSettingsMock),
    );

    const plan = await (settlement as any).buildSettlementPlan({
      orderId: 'ord-mv-50',
      orderNumber: 'OTL-MV-50',
      orderType: 'STANDARD',
      vendorId: null,
      driverId: 'drv-1',
      driverShiftId: null,
      zoneId: 'zone-1',
      grandTotal: 270,
      upfrontAmount: 0,
      distanceKm: 5,
      driverTier: 'SILVER',
      deliveryFee: 45,
      multiVendorDeliveryDiscountAmount: 5,
      multiVendorDeliveryDiscountPercent: 10,
      goldSurchargeAmount: 0,
      driverBonusFee: 0,
      subtotal: 225,
      serviceFee: 0,
      tax: 0,
      commissionRate: 10,
      deliveryCommissionRate: 20,
      isContracted: true,
      paymentMethod: 'CASH_ON_DELIVERY',
      customerId: 'cust-1',
      coinsEarned: 0,
      coinsUsed: 0,
      discount: 0,
    });

    expect(plan.commission).toBe(22.5); // 12.50 + 10.00
    expect(plan.driverEarnings).toBe(31.5); // 70% of 45
    expect(plan.managerPayouts).toEqual([
      { managerId: 'mgr-1', amount: 4.5, deliveryGroupId: 'grp-1' },
    ]);
    // Total platform revenue = 22.50 store commission + 9.00 delivery profit = 31.50
    expect(plan.platformRevenue).toBe(31.5);
  });

  it('auto-syncs multiVendorDriverPercentage = 100 - platform - manager (70%) in PlatformSettingsService', async () => {
    let savedData: any;
    const prismaMock: any = {
      platformSetting: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'default',
          silverMinOrders: 10,
          goldMinOrders: 30,
          driverSearchRadiusKm: 5,
          driverSearchRadiusMaxKm: 15,
          batchedDeliveryCommissionRate: 40,
          batchedDriverManagerCommissionRate: 10,
          stackedOrderDriverPercentage: 50,
          multiVendorDeliveryCommissionRate: 25,
          multiVendorDriverManagerCommissionRate: 10,
          multiVendorDeliveryDiscountPercent: 10,
          multiVendorDriverPercentage: 65,
        }),
        upsert: jest.fn().mockImplementation(({ update }) => {
          savedData = update;
          return Promise.resolve({ id: 'default', ...update });
        }),
      },
    };

    const svc = new PlatformSettingsService(
      prismaMock,
      {} as any,
      { emit: jest.fn() } as any,
      { get: jest.fn(), set: jest.fn(), del: jest.fn() } as any,
    );

    await svc.updateSettings({
      multiVendorDeliveryCommissionRate: 20,
      multiVendorDriverManagerCommissionRate: 10,
    } as any);

    expect(savedData.multiVendorDriverPercentage).toBe(70);
  });
});
