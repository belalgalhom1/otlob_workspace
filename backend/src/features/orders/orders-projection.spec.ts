import { Role } from '@prisma/client';
import { OrdersService } from './orders.service';

describe('OrdersService financial projections & vendor isolation', () => {
  let ordersService: OrdersService;
  let mockPrisma: any;

  beforeEach(() => {
    mockPrisma = {
      vendorMember: { findFirst: jest.fn() },
      driver: { findUnique: jest.fn() },
      customer: { findUnique: jest.fn() },
    };

    ordersService = new OrdersService({} as any, mockPrisma, {
      getSettings: jest.fn().mockResolvedValue({
        deliveryCommissionRate: 20,
        driverManagerCommissionRate: 10,
      }),
    } as any);
  });

  describe('projectForDriver', () => {
    it('calculates net cashToPay for contracted store and full cashToPay for uncontracted store', async () => {
      const actor = { sub: 'user-driver-1' } as any;
      mockPrisma.driver.findUnique.mockResolvedValue({ id: 'driver-1' });

      const mockOrder = {
        id: 'order-123',
        status: 'READY_FOR_PICKUP',
        paymentMethod: 'CASH_ON_DELIVERY',
        paymentStatus: 'PENDING',
        deliveryFee: 40,
        deliveryGroups: [
          {
            id: 'group-1',
            sequence: 1,
            primaryDriverId: 'driver-1',
            deliveryFee: 40,
            status: 'READY_FOR_PICKUP',
            items: [
              { fulfillmentId: 'ff-contracted', sequence: 1 },
              { fulfillmentId: 'ff-uncontracted', sequence: 2 },
            ],
          },
        ],
        vendorFulfillments: [
          {
            id: 'ff-contracted',
            vendorId: 'vendor-contracted',
            subtotal: 500,
            commissionRate: 20,
            vendor: {
              name: 'Contracted Restaurant',
              isContracted: true,
              commissionRate: 20,
            },
            vendorBranch: {
              name: 'Branch 1',
              isContracted: true,
              commissionRate: 20,
            },
          },
          {
            id: 'ff-uncontracted',
            vendorId: 'vendor-uncontracted',
            subtotal: 300,
            commissionRate: 15,
            vendor: {
              name: 'Uncontracted Supermarket',
              isContracted: false,
              commissionRate: 15,
            },
            vendorBranch: {
              name: 'Branch 2',
              isContracted: false,
              commissionRate: 15,
            },
          },
        ],
        items: [],
      };

      const projected = await (ordersService as any).projectForDriver(
        mockOrder,
        actor,
      );

      expect(projected.financials).toBeDefined();
      const storePayments = projected.financials.storePayments;
      expect(storePayments).toHaveLength(2);

      // Contracted store: 500 EGP - 20% (100 EGP) = 400 EGP
      const contractedPayment = storePayments.find(
        (p: any) => p.fulfillmentId === 'ff-contracted',
      );
      expect(contractedPayment.isContracted).toBe(true);
      expect(contractedPayment.subtotal).toBe(500);
      expect(contractedPayment.commissionAmount).toBe(100);
      expect(contractedPayment.cashToPay).toBe(400);

      // Uncontracted store: 300 EGP full cashToPay
      const uncontractedPayment = storePayments.find(
        (p: any) => p.fulfillmentId === 'ff-uncontracted',
      );
      expect(uncontractedPayment.isContracted).toBe(false);
      expect(uncontractedPayment.subtotal).toBe(300);
      expect(uncontractedPayment.commissionAmount).toBe(0);
      expect(uncontractedPayment.cashToPay).toBe(300);

      // Total cashToPayStore is 400 + 300 = 700 EGP
      expect(projected.financials.cashToPayStore).toBe(700);
    });

    it('aggregates multiple delivery groups when assigned to the same driver', async () => {
      const actor = { sub: 'user-driver-1' } as any;
      mockPrisma.driver.findUnique.mockResolvedValue({ id: 'driver-1' });

      const mockOrder = {
        id: 'order-multigroup',
        status: 'DRIVER_ASSIGNED',
        paymentMethod: 'CASH_ON_DELIVERY',
        paymentStatus: 'PENDING',
        deliveryFee: 60,
        deliveryGroups: [
          {
            id: 'group-1',
            sequence: 1,
            primaryDriverId: 'driver-1',
            deliveryFee: 30,
            status: 'DRIVER_ASSIGNED',
            items: [{ fulfillmentId: 'ff-store-1', sequence: 1 }],
          },
          {
            id: 'group-2',
            sequence: 2,
            primaryDriverId: 'driver-1',
            deliveryFee: 30,
            status: 'DRIVER_ASSIGNED',
            items: [{ fulfillmentId: 'ff-store-2', sequence: 1 }],
          },
        ],
        vendorFulfillments: [
          {
            id: 'ff-store-1',
            vendorId: 'vendor-1',
            subtotal: 200,
            commissionRate: 10,
            vendor: { name: 'Store 1', isContracted: true },
            vendorBranch: { name: 'Branch 1', isContracted: true },
          },
          {
            id: 'ff-store-2',
            vendorId: 'vendor-2',
            subtotal: 300,
            commissionRate: 10,
            vendor: { name: 'Store 2', isContracted: false },
            vendorBranch: { name: 'Branch 2', isContracted: false },
          },
        ],
        items: [
          { id: 'i1', fulfillmentId: 'ff-store-1' },
          { id: 'i2', fulfillmentId: 'ff-store-2' },
        ],
      };

      const projected = await (ordersService as any).projectForDriver(
        mockOrder,
        actor,
      );

      expect(projected.vendorFulfillments).toHaveLength(2);
      expect(projected.financials.storePayments).toHaveLength(2);
      // Combined goods (200 + 300) + combined delivery fee (30 + 30) = 560
      expect(projected.grandTotal).toBe(560);
      expect(projected.items).toHaveLength(2);
    });
    it('calculates driverEarnings matching dispatch and settlement commission rates (net 70%)', async () => {
      const actor = { sub: 'user-driver-1' } as any;
      mockPrisma.driver.findUnique.mockResolvedValue({
        id: 'driver-1',
        tier: 'GOLD',
      });

      const mockOrder = {
        id: 'order-single',
        status: 'DRIVER_ASSIGNED',
        paymentMethod: 'CASH_ON_DELIVERY',
        deliveryFee: 30,
        subtotal: 100,
        grandTotal: 130,
      };

      const projected = await (ordersService as any).projectForDriver(
        mockOrder,
        actor,
      );

      // 30 deliveryFee * (1 - 0.20 platform - 0.10 supervisor) = 21 EGP
      expect(projected.driverEarnings).toBe(21);
      expect(projected.financials.driverEarnings).toBe(21);
      expect(projected.deliveryFee).toBe(30);
    });
  });

  describe('projectForVendor', () => {
    it('isolates vendor data and strips other stores and delivery groups', async () => {
      const actor = { sub: 'user-vendor-1' } as any;

      const mockOrder = {
        id: 'order-multistore',
        status: 'READY_FOR_PICKUP',
        vendorFulfillments: [
          {
            id: 'ff-vendor-1',
            vendorId: 'vendor-1',
            subtotal: 500,
            commissionRate: 20,
            vendor: { name: 'My Bakery', isContracted: true },
            vendorBranch: { name: 'Branch Downtown', isContracted: true },
            items: [
              {
                id: 'item-1',
                name: 'Croissant',
                price: 50,
                quantity: 10,
                fulfillmentId: 'ff-vendor-1',
              },
            ],
          },
          {
            id: 'ff-vendor-2',
            vendorId: 'vendor-2',
            subtotal: 900,
            commissionRate: 15,
            vendor: { name: 'Secret Other Store', isContracted: false },
            vendorBranch: { name: 'Branch Other', isContracted: false },
            items: [
              {
                id: 'item-2',
                name: 'Secret Perfume',
                price: 900,
                quantity: 1,
                fulfillmentId: 'ff-vendor-2',
              },
            ],
          },
        ],
        deliveryGroups: [
          {
            id: 'group-internal',
            sequence: 1,
            details: 'secret route coordinates',
          },
        ],
        items: [
          { id: 'item-1', name: 'Croissant', fulfillmentId: 'ff-vendor-1' },
          {
            id: 'item-2',
            name: 'Secret Perfume',
            fulfillmentId: 'ff-vendor-2',
          },
        ],
      };

      const vendorProjection = await (ordersService as any).projectForVendor(
        mockOrder,
        actor,
        'vendor-1',
      );

      // 1. Only vendor-1's fulfillment is visible
      expect(vendorProjection.vendorFulfillments).toHaveLength(1);
      expect(vendorProjection.vendorFulfillments[0].vendorId).toBe('vendor-1');

      // 2. Only vendor-1's items are visible
      expect(vendorProjection.items).toHaveLength(1);
      expect(vendorProjection.items[0].name).toBe('Croissant');

      // 3. deliveryGroups routing is completely sanitized
      expect(vendorProjection.deliveryGroups).toHaveLength(0);

      // 4. Financials for contracted store: 500 subtotal - 20% (100) = 400 netPayout
      expect(vendorProjection.financials.storeSubtotal).toBe(500);
      expect(vendorProjection.financials.commissionAmount).toBe(100);
      expect(vendorProjection.financials.netPayout).toBe(400);
      expect(vendorProjection.financials.cashToCollectFromDriver).toBe(400);
    });
  });

  describe('enrichWithAdminHelpers (Super Admin multi-vendor visibility)', () => {
    it('synthesizes multi-vendor object and full storePayments breakdown for admin', async () => {
      const mockOrder = {
        id: 'mv-order-1',
        orderNumber: 'ORD-MV-100',
        status: 'PENDING',
        paymentMethod: 'CASH_ON_DELIVERY',
        subtotal: 1000,
        deliveryFee: 50,
        grandTotal: 1050,
        vendorId: null,
        vendor: null,
        vendorBranch: null,
        vendorFulfillments: [
          {
            id: 'ff-1',
            vendorId: 'vendor-1',
            status: 'PENDING',
            subtotal: 600,
            commissionRate: 20,
            vendor: {
              storeName: 'Burger Joint',
              storeNameAr: 'برجر جوينت',
              isContracted: true,
            },
            vendorBranch: {
              name: 'Main Branch',
              nameAr: 'الفرع الرئيسي',
              address: 'Cairo',
              isContracted: true,
            },
          },
          {
            id: 'ff-2',
            vendorId: 'vendor-2',
            status: 'PENDING',
            subtotal: 400,
            commissionRate: 10,
            vendor: {
              storeName: 'Juice Bar',
              storeNameAr: 'عصائر النعيم',
              isContracted: false,
            },
            vendorBranch: {
              name: 'Branch 2',
              nameAr: 'فرع 2',
              address: 'Giza',
              isContracted: false,
            },
          },
        ],
      };

      const adminEnriched = await (ordersService as any).enrichWithAdminHelpers(
        mockOrder,
      );

      expect(adminEnriched.isMultiVendor).toBe(true);
      expect(adminEnriched.vendor).toBeDefined();
      expect(adminEnriched.vendor.isMultiVendor).toBe(true);
      expect(adminEnriched.vendor.storeNameAr).toBe(
        'برجر جوينت + عصائر النعيم',
      );
      expect(adminEnriched.vendor.storeName).toBe('Burger Joint + Juice Bar');
      expect(adminEnriched.vendorBranch).toBeNull();

      // Financials breakdown
      expect(adminEnriched.financials.storePayments).toHaveLength(2);
      expect(adminEnriched.financials.storePayments[0].vendorName).toBe(
        'برجر جوينت',
      );
      expect(adminEnriched.financials.storePayments[0].cashToPay).toBe(480); // 600 - 20%
      expect(adminEnriched.financials.storePayments[1].vendorName).toBe(
        'عصائر النعيم',
      );
      expect(adminEnriched.financials.storePayments[1].cashToPay).toBe(400); // uncontracted full 400
      expect(adminEnriched.financials.cashToPayStore).toBe(880);
      expect(adminEnriched.financials.isStorePrepaid).toBe(false); // since one is uncontracted
    });

    it('sums per-group driverEarnings with per-group stacked flag & tier and reuses prefetched settings', async () => {
      const getSettingsMock = jest.fn().mockResolvedValue({
        deliveryCommissionRate: 20,
        driverManagerCommissionRate: 10,
        stackedOrderDriverPercentage: 50,
        multiVendorDeliveryCommissionRate: 15,
        multiVendorDriverManagerCommissionRate: 10,
      });

      const scopedService = new OrdersService({} as any, mockPrisma, {
        getSettings: getSettingsMock,
      } as any);

      const prefetched = await getSettingsMock();
      expect(getSettingsMock).toHaveBeenCalledTimes(1);

      const mockOrder = {
        id: 'mv-order-2',
        paymentMethod: 'CASH_ON_DELIVERY',
        grandTotal: 260,
        deliveryFee: 60,
        vendorFulfillments: [{ id: 'f1' }, { id: 'f2' }],
        deliveryGroups: [
          {
            id: 'g1',
            sequence: 1,
            status: 'DRIVER_ASSIGNED',
            isStacked: false,
            deliveryFee: 40,
            primaryDriver: { tier: 'GOLD' },
          },
          {
            id: 'g2',
            sequence: 2,
            status: 'DRIVER_ASSIGNED',
            isStacked: true,
            deliveryFee: 20,
            primaryDriver: { tier: 'BRONZE' },
          },
        ],
      };

      const enriched = await (scopedService as any).enrichWithAdminHelpers(
        mockOrder,
        prefetched,
      );

      // getSettings was NOT called again per order!
      expect(getSettingsMock).toHaveBeenCalledTimes(1);
      // g1 (GOLD, multi-vendor non-stacked): 40 * (1 - (15+10)/100 = 0.75) = 30
      // g2 (BRONZE, stacked): 20 * 0.5 = 10 (no hardcoded -2)
      expect(enriched.financials.driverEarnings).toBe(40);
    });
  });

  describe('Image & identity projection (vendor logos, driver avatars, product images)', () => {
    it('projectForVendor resolves portion-specific driver avatar, vendor logo, and product imageUrls cleanly on multi-vendor split deliveries', async () => {
      const actor = { sub: 'user-vendor-b', role: 'VENDOR_MEMBER' } as any;
      mockPrisma.vendorMember = {
        findMany: jest
          .fn()
          .mockResolvedValue([
            { vendorId: 'vendor-b', branchId: null, role: 'OWNER' },
          ]),
      };

      const order = {
        id: 'mv-img-1',
        status: 'DRIVER_ASSIGNED',
        paymentMethod: 'CASH_ON_DELIVERY',
        subtotal: 400,
        grandTotal: 450,
        vendorFulfillments: [
          {
            id: 'ff-a',
            vendorId: 'vendor-a',
            status: 'PREPARING',
            subtotal: 150,
            vendor: {
              id: 'vendor-a',
              storeName: 'Store A',
              logo: '/logos/a.png',
            },
            items: [
              {
                id: 'item-a1',
                fulfillmentId: 'ff-a',
                productName: 'A Burger',
                product: { imageUrl: '/products/a1.png' },
              },
            ],
          },
          {
            id: 'ff-b',
            vendorId: 'vendor-b',
            status: 'PREPARING',
            subtotal: 250,
            vendor: {
              id: 'vendor-b',
              storeName: 'Store B',
              logo: '/logos/b.png',
            },
            items: [
              {
                id: 'item-b1',
                fulfillmentId: 'ff-b',
                productName: 'B Pizza',
                product: { imageUrl: '/products/b1.png' },
              },
            ],
          },
        ],
        deliveryGroups: [
          {
            id: 'grp-a',
            sequence: 1,
            status: 'DRIVER_ASSIGNED',
            isPaymentCollector: true,
            primaryDriverId: 'drv-a',
            primaryDriver: {
              id: 'drv-a',
              name: 'Driver A',
              avatar: '/avatars/driver-a.png',
              user: {
                id: 'u-da',
                name: 'Driver A',
                phone: '0101',
                avatar: '/avatars/driver-a.png',
              },
            },
            items: [{ fulfillmentId: 'ff-a', sequence: 1 }],
          },
          {
            id: 'grp-b',
            sequence: 2,
            status: 'DRIVER_ASSIGNED',
            isPaymentCollector: false,
            primaryDriverId: 'drv-b',
            primaryDriver: {
              id: 'drv-b',
              name: 'Driver B',
              avatar: null,
              user: {
                id: 'u-db',
                name: 'Driver B',
                phone: '0102',
                avatar: '/avatars/user-driver-b.png',
              },
            },
            items: [{ fulfillmentId: 'ff-b', sequence: 1 }],
          },
        ],
        items: [
          {
            id: 'item-a1',
            fulfillmentId: 'ff-a',
            productName: 'A Burger',
            product: { imageUrl: '/products/a1.png' },
          },
          {
            id: 'item-b1',
            fulfillmentId: 'ff-b',
            productName: 'B Pizza',
            product: { imageUrl: '/products/b1.png' },
          },
        ],
      };

      const projectedB = await (ordersService as any).projectForVendor(
        order,
        actor,
        'vendor-b',
      );

      expect(projectedB.vendor?.logo).toBe('/logos/b.png');
      expect(projectedB.driverId).toBe('drv-b');
      expect(projectedB.driver?.name).toBe('Driver B');
      expect(projectedB.driver?.avatar).toBe('/avatars/user-driver-b.png');
      expect(projectedB.items).toHaveLength(1);
      expect(projectedB.items[0].productName).toBe('B Pizza');
      expect(projectedB.items[0].imageUrl).toBe('/products/b1.png');
      expect(projectedB.items[0].product?.imageUrl).toBe('/products/b1.png');
      expect(projectedB.vendorFulfillments).toHaveLength(1);
    });

    it('projectForCustomer and projectForDriver preserve per-vendor logos, normalized driver avatar, and product imageUrls', async () => {
      mockPrisma.driver.findUnique.mockResolvedValue({
        id: 'drv-1',
        tier: 'GOLD',
      });

      const order = {
        id: 'mv-img-2',
        status: 'READY_FOR_PICKUP',
        paymentMethod: 'CASH_ON_DELIVERY',
        grandTotal: 500,
        deliveryFee: 30,
        vendorFulfillments: [
          {
            id: 'ff-1',
            vendorId: 'v-1',
            status: 'READY_FOR_PICKUP',
            subtotal: 200,
            vendor: {
              id: 'v-1',
              storeName: 'Bakery',
              logo: '/logos/bakery.png',
            },
            items: [],
          },
          {
            id: 'ff-2',
            vendorId: 'v-2',
            status: 'PREPARING',
            subtotal: 270,
            vendor: {
              id: 'v-2',
              storeName: 'Coffee',
              logo: '/logos/coffee.png',
            },
            items: [],
          },
        ],
        deliveryGroups: [
          {
            id: 'grp-1',
            sequence: 1,
            status: 'DRIVER_ASSIGNED',
            isPaymentCollector: true,
            primaryDriverId: 'drv-1',
            primaryDriver: {
              id: 'drv-1',
              name: 'Captain Karim',
              avatar: null,
              user: {
                id: 'u-1',
                name: 'Captain Karim',
                phone: '0109',
                avatar: '/avatars/karim.png',
              },
            },
            items: [
              { fulfillmentId: 'ff-1', sequence: 1 },
              { fulfillmentId: 'ff-2', sequence: 2 },
            ],
          },
        ],
        items: [
          {
            id: 'i-1',
            fulfillmentId: 'ff-1',
            productName: 'Croissant',
            product: { imageUrl: '/products/croissant.png' },
          },
          {
            id: 'i-2',
            fulfillmentId: 'ff-2',
            productName: 'Latte',
            product: { imageUrl: '/products/latte.png' },
          },
        ],
      };

      const custProjected = (ordersService as any).projectForCustomer(order);
      expect(custProjected.driver?.avatar).toBe('/avatars/karim.png');
      expect(custProjected.vendorFulfillments[0].vendor.logo).toBe(
        '/logos/bakery.png',
      );
      expect(custProjected.vendorFulfillments[1].vendor.logo).toBe(
        '/logos/coffee.png',
      );
      expect(custProjected.vendorFulfillments[0].items[0].imageUrl).toBe(
        '/products/croissant.png',
      );
      expect(custProjected.vendorFulfillments[1].items[0].imageUrl).toBe(
        '/products/latte.png',
      );

      const drvProjected = await (ordersService as any).projectForDriver(
        order,
        { sub: 'u-1' },
      );
      expect(drvProjected.vendorFulfillments[0].vendor.logo).toBe(
        '/logos/bakery.png',
      );
      expect(drvProjected.vendorFulfillments[1].vendor.logo).toBe(
        '/logos/coffee.png',
      );
      expect(drvProjected.vendorFulfillments[0].items[0].product.imageUrl).toBe(
        '/products/croissant.png',
      );
      expect(drvProjected.vendorFulfillments[1].items[0].product.imageUrl).toBe(
        '/products/latte.png',
      );
      expect(drvProjected.items.map((i: any) => i.imageUrl)).toEqual([
        '/products/croissant.png',
        '/products/latte.png',
      ]);
    });

    it('falls back to coverImage per vendor when logo is null across Admin, Vendor, Customer, and Driver projections without cross-vendor leakage', async () => {
      mockPrisma.vendorMember = {
        findMany: jest
          .fn()
          .mockResolvedValue([
            { vendorId: 'v-bk', branchId: null, role: 'OWNER' },
          ]),
      };
      mockPrisma.driver.findUnique.mockResolvedValue({
        id: 'drv-1',
        tier: 'SILVER',
      });

      const singleOrder = {
        id: 'ord-bk-1',
        status: 'PENDING',
        paymentMethod: 'CASH_ON_DELIVERY',
        grandTotal: 120,
        deliveryFee: 20,
        vendorFulfillments: [
          {
            id: 'ff-bk',
            vendorId: 'v-bk',
            status: 'PENDING',
            subtotal: 100,
            vendor: {
              id: 'v-bk',
              storeName: 'Burger King',
              logo: null,
              coverImage: '/media/vendors/covers/bk-cover.webp',
            },
            items: [],
          },
        ],
        deliveryGroups: [],
        items: [],
      };

      const adminProjected = await (ordersService as any).enrichWithAdminHelpers(
        singleOrder,
      );
      expect(adminProjected.vendor?.logo).toBe(
        '/media/vendors/covers/bk-cover.webp',
      );
      expect(adminProjected.vendorFulfillments[0].vendor.logo).toBe(
        '/media/vendors/covers/bk-cover.webp',
      );
      expect(adminProjected.financials.storePayments[0].vendorLogo).toBe(
        '/media/vendors/covers/bk-cover.webp',
      );

      const vendorProjected = await (ordersService as any).projectForVendor(
        singleOrder,
        { sub: 'u-bk', role: 'VENDOR_MEMBER' },
        'v-bk',
      );
      expect(vendorProjected.vendor?.logo).toBe(
        '/media/vendors/covers/bk-cover.webp',
      );

      const multiOrder = {
        ...singleOrder,
        id: 'ord-mv-mix',
        vendorFulfillments: [
          singleOrder.vendorFulfillments[0],
          {
            id: 'ff-cafe',
            vendorId: 'v-cafe',
            status: 'PENDING',
            subtotal: 80,
            vendor: {
              id: 'v-cafe',
              storeName: 'Explicit Cafe',
              logo: '/media/vendors/logos/cafe-logo.webp',
              coverImage: '/media/vendors/covers/cafe-cover.webp',
            },
            items: [],
          },
          {
            id: 'ff-empty',
            vendorId: 'v-empty',
            status: 'PENDING',
            subtotal: 50,
            vendor: {
              id: 'v-empty',
              storeName: 'No Logo Store',
              logo: null,
              coverImage: null,
            },
            items: [],
          },
        ],
      };

      const adminMulti = await (ordersService as any).enrichWithAdminHelpers(
        multiOrder,
      );
      expect(adminMulti.vendorFulfillments[0].vendor.logo).toBe(
        '/media/vendors/covers/bk-cover.webp',
      );
      expect(adminMulti.vendorFulfillments[1].vendor.logo).toBe(
        '/media/vendors/logos/cafe-logo.webp',
      );
      expect(adminMulti.vendorFulfillments[2].vendor.logo).toBeNull();
      expect(adminMulti.financials.storePayments.map((s: any) => s.vendorLogo)).toEqual([
        '/media/vendors/covers/bk-cover.webp',
        '/media/vendors/logos/cafe-logo.webp',
        null,
      ]);

      const custMulti = (ordersService as any).projectForCustomer(multiOrder);
      expect(
        custMulti.vendorFulfillments.map((f: any) => f.vendor.logo),
      ).toEqual([
        '/media/vendors/covers/bk-cover.webp',
        '/media/vendors/logos/cafe-logo.webp',
        null,
      ]);

      const drvMulti = await (ordersService as any).projectForDriver(
        multiOrder,
        { sub: 'u-drv' },
      );
      expect(
        drvMulti.vendorFulfillments.map((f: any) => f.vendor.logo),
      ).toEqual([
        '/media/vendors/covers/bk-cover.webp',
        '/media/vendors/logos/cafe-logo.webp',
        null,
      ]);
    });

    it('normalizes primaryDriver and assistDriver avatars from user.avatar when driver.avatar is blank/null across Admin and Vendor projections', async () => {
      mockPrisma.vendorMember = {
        findMany: jest
          .fn()
          .mockResolvedValue([
            { vendorId: 'v-1', branchId: null, role: 'OWNER' },
          ]),
      };

      const orderWithDrivers = {
        id: 'ord-drv-av',
        status: 'DRIVER_ASSIGNED',
        paymentMethod: 'CASH_ON_DELIVERY',
        grandTotal: 150,
        deliveryFee: 25,
        vendorFulfillments: [
          {
            id: 'ff-1',
            vendorId: 'v-1',
            status: 'PREPARING',
            subtotal: 125,
            vendor: { id: 'v-1', storeName: 'Store One', logo: '/logo.webp' },
            items: [],
          },
        ],
        deliveryGroups: [
          {
            id: 'grp-1',
            status: 'DRIVER_ASSIGNED',
            isPaymentCollector: true,
            primaryDriverId: 'drv-1',
            primaryDriver: {
              id: 'drv-1',
              name: 'Karim Captain',
              avatar: '   ',
              user: {
                id: 'u-drv-1',
                name: 'Karim Captain',
                phone: '01112223344',
                avatar: '/media/drivers/avatars/karim.webp',
              },
            },
            assistDriverId: 'drv-2',
            assistDriver: {
              id: 'drv-2',
              name: 'Tarek Helper',
              avatar: 'null',
              user: {
                id: 'u-drv-2',
                name: 'Tarek Helper',
                phone: '01223334455',
                avatar: null,
              },
            },
            items: [{ fulfillmentId: 'ff-1' }],
          },
        ],
        items: [],
      };

      const adminProjected = await (ordersService as any).enrichWithAdminHelpers(
        orderWithDrivers,
      );
      expect(adminProjected.driver?.avatar).toBe(
        '/media/drivers/avatars/karim.webp',
      );
      expect(adminProjected.deliveryGroups[0].primaryDriver?.avatar).toBe(
        '/media/drivers/avatars/karim.webp',
      );
      expect(adminProjected.assistDriver?.avatar).toBeNull();
      expect(adminProjected.deliveryGroups[0].assistDriver?.avatar).toBeNull();

      const vendorProjected = await (ordersService as any).projectForVendor(
        orderWithDrivers,
        { sub: 'u-vendor', role: 'VENDOR_MEMBER' },
        'v-1',
      );
      expect(vendorProjected.driver?.avatar).toBe(
        '/media/drivers/avatars/karim.webp',
      );
      expect(vendorProjected.driver?.user?.avatar).toBe(
        '/media/drivers/avatars/karim.webp',
      );
      expect(vendorProjected.assistDriver?.id).toBe('drv-2');
      expect(vendorProjected.assistDriver?.avatar).toBeNull();
    });

    it('orders multi-vendor fulfillments farthest-to-nearest and attaches stopSequence + fulfillmentSummary on Customer and Admin projections', async () => {
      const customerLoc = { type: 'Point', coordinates: [31.2, 30.0] };
      const nearBranch = {
        name: 'Near Branch',
        location: { type: 'Point', coordinates: [31.21, 30.0] }, // ~1 km
      };
      const farBranch = {
        name: 'Far Branch',
        location: { type: 'Point', coordinates: [31.32, 30.0] }, // ~11.5 km
      };

      const multiOrder = {
        id: 'ord-mv-seq',
        type: 'STANDARD',
        status: 'PARTIALLY_PICKED_UP',
        paymentMethod: 'CASH_ON_DELIVERY',
        grandTotal: 250,
        deliveryFee: 30,
        deliveryLocation: customerLoc,
        deliveryGroups: [
          {
            id: 'grp-1',
            sequence: 1,
            status: 'PARTIALLY_PICKED_UP',
            items: [
              { fulfillmentId: 'ff-far', sequence: 1 },
              { fulfillmentId: 'ff-near', sequence: 2 },
            ],
          },
        ],
        vendorFulfillments: [
          // Intentionally out of order in DB result
          {
            id: 'ff-near',
            vendorId: 'v-near',
            status: 'READY_FOR_PICKUP',
            subtotal: 100,
            vendor: { id: 'v-near', storeName: 'Near Cafe' },
            vendorBranch: nearBranch,
            items: [],
          },
          {
            id: 'ff-far',
            vendorId: 'v-far',
            status: 'PICKED_UP',
            pickedUpAt: new Date('2026-12-05T10:00:00Z'),
            subtotal: 150,
            vendor: { id: 'v-far', storeName: 'Far Grill' },
            vendorBranch: farBranch,
            items: [],
          },
        ],
        items: [],
      };

      const custProj = (ordersService as any).projectForCustomer(multiOrder);
      expect(custProj.vendorFulfillments.map((f: any) => f.id)).toEqual([
        'ff-far',
        'ff-near',
      ]);
      expect(
        custProj.vendorFulfillments.map((f: any) => f.stopSequence),
      ).toEqual([1, 2]);
      expect(
        custProj.vendorFulfillments.map((f: any) => f.deliveryGroupId),
      ).toEqual(['grp-1', 'grp-1']);
      expect(custProj.fulfillmentSummary).toEqual(
        expect.objectContaining({
          totalStops: 2,
          completedStops: 1,
          currentStopSequence: 2,
          currentStopBranchName: 'Near Branch',
          isFullyCollected: false,
        }),
      );

      const adminProj = await (ordersService as any).enrichWithAdminHelpers(
        multiOrder,
      );
      expect(adminProj.vendorFulfillments.map((f: any) => f.id)).toEqual([
        'ff-far',
        'ff-near',
      ]);
      expect(
        adminProj.vendorFulfillments.map((f: any) => f.stopSequence),
      ).toEqual([1, 2]);
      expect(
        adminProj.financials.storePayments.map((p: any) => p.fulfillmentId),
      ).toEqual(['ff-far', 'ff-near']);
      expect(adminProj.fulfillmentSummary).toEqual(
        expect.objectContaining({
          totalStops: 2,
          completedStops: 1,
          currentStopSequence: 2,
          isFullyCollected: false,
        }),
      );

      // Without deliveryGroups metadata, falls back to descending distance-to-customer
      const noGroupsOrder = { ...multiOrder, deliveryGroups: [] };
      const fallbackCust = (ordersService as any).projectForCustomer(
        noGroupsOrder,
      );
      expect(fallbackCust.vendorFulfillments.map((f: any) => f.id)).toEqual([
        'ff-far',
        'ff-near',
      ]);
    });

    it('exposes platformDeliveryProfit exclusively for SUPER_ADMIN with accurate manager & tier accounting', async () => {
      const baseDeliveryOrder = {
        id: 'ord-profit-1',
        type: 'STANDARD',
        status: 'DELIVERED',
        paymentMethod: 'CASH_ON_DELIVERY',
        paymentStatus: 'PENDING',
        subtotal: 200,
        deliveryFee: 30,
        grandTotal: 230,
        upfrontAmount: 0,
        goldSurchargeAmount: 0,
        vendorFulfillments: [],
        items: [],
        deliveryGroups: [
          {
            id: 'grp-1',
            sequence: 1,
            status: 'DELIVERED',
            deliveryFee: 30,
            isStacked: false,
            isPaymentCollector: true,
            primaryDriverId: 'drv-1',
            primaryDriver: {
              id: 'drv-1',
              tier: 'SILVER',
              managerAssignment: { driverManagerId: 'mgr-1' },
            },
          },
        ],
      };

      // SUPER_ADMIN gets platformDeliveryProfit = 30 - 21 (driver 70%) - 3 (manager 10%) = 6
      const superAdminProj = await (ordersService as any).enrichWithAdminHelpers(
        baseDeliveryOrder,
        undefined,
        Role.SUPER_ADMIN,
      );
      expect(superAdminProj.driverEarnings).toBe(21);
      expect(superAdminProj.driverManagerCommission).toBe(3);
      expect(superAdminProj.platformDeliveryProfit).toBe(6);
      expect(superAdminProj.financials.platformDeliveryProfit).toBe(6);

      // Driver WITHOUT manager -> platform keeps unclaimed supervisor share: 30 - 21 - 0 = 9
      const noManagerOrder = {
        ...baseDeliveryOrder,
        deliveryGroups: [
          {
            ...baseDeliveryOrder.deliveryGroups[0],
            primaryDriver: {
              id: 'drv-1',
              tier: 'SILVER',
              managerAssignment: null,
            },
          },
        ],
      };
      const noManagerProj = await (ordersService as any).enrichWithAdminHelpers(
        noManagerOrder,
        undefined,
        Role.SUPER_ADMIN,
      );
      expect(noManagerProj.driverManagerCommission).toBe(0);
      expect(noManagerProj.platformDeliveryProfit).toBe(9);

      // Regular ADMIN does NOT receive platformDeliveryProfit
      const regularAdminProj = await (ordersService as any).enrichWithAdminHelpers(
        baseDeliveryOrder,
        undefined,
        Role.ADMIN,
      );
      expect(regularAdminProj.platformDeliveryProfit).toBeUndefined();
      expect(regularAdminProj.financials.platformDeliveryProfit).toBeUndefined();

      // Settled order uses exact driverManagerTransactions ledger (DELIVERY_SHARE + BRONZE_PENALTY)
      const settledOrder = {
        ...baseDeliveryOrder,
        settledAt: new Date('2026-12-13T08:00:00Z'),
        driverManagerTransactions: [
          { type: 'DELIVERY_SHARE', amount: 3 },
          { type: 'BRONZE_PENALTY', amount: -1 },
        ],
      };
      const settledProj = await (ordersService as any).enrichWithAdminHelpers(
        settledOrder,
        undefined,
        Role.SUPER_ADMIN,
      );
      expect(settledProj.driverManagerCommission).toBe(2);
      expect(settledProj.platformDeliveryProfit).toBe(7);
    });
  });
});
