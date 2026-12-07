import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  UnauthorizedException,
} from '@nestjs/common';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import {
  DriverAssistRequestStatus,
  DriverStatus,
  MessageType,
  OrderStatus,
  OrderVendorFulfillmentStatus,
  PaymentMethod,
  PaymentStatus,
  Permission,
  Role,
  VendorMemberRole,
  VendorStatus,
} from '@prisma/client';
import {
  AuthErrors,
  CartErrors,
  CommonErrors,
  DriverErrors,
  OrderErrors,
  ProductErrors,
  UserErrors,
  VendorErrors,
} from '../common/constants/response.constants';
import { EVENTS, ChatConversationClosedEvent } from '../common/events';
import { StorageService } from '../infrastructure/storage/storage.service';
import { RedisService } from '../infrastructure/redis/redis.service';
import { OtpService } from './otp/otp.service';
import { JwtStrategy } from './auth/strategies/jwt.strategy';
import { VendorsService } from './vendors/vendors.service';
import { VendorMembersService } from './vendors/members/vendor-members.service';
import { ProductsService } from './vendors/products/products.service';
import { UpdateProductVariantDto } from './vendors/products/dto/product.dto';
import { ConfirmPaymentDto } from './orders/dto/order.dto';
import { OrderCancellationService } from './orders/transitions/order-cancellation.service';
import { CartService } from './cart/cart.service';
import { DriversService } from './drivers/drivers.service';
import { DriverAssistService } from './drivers/driver-assist.service';
import { DriverShiftPoolsService } from './driver-shifts/driver-shift-pools.service';
import { DriverShiftsService } from './driver-shifts/driver-shifts.service';
import { DriverShiftSwapWaitlistService } from './driver-shifts/driver-shift-swap-waitlist.service';
import { WalletService } from './wallet/wallet.service';
import { OrderAuthorizationHelper } from './orders/helpers/order-authorization.helper';
import { StockService } from './orders/helpers/stock.service';
import { runOrderTxWithRetry } from './orders/helpers/order-tx-retry.helper';

describe('Backend Security Audit Remediations (VULN-01 through VULN-16)', () => {
  describe('VULN-01: OtpService normalization, hashing & rate limiting', () => {
    it('normalizes identifier case, stores SHA-256 hash instead of plaintext, and rate-limits generation', async () => {
      const store = new Map<string, string>();
      const counters = new Map<string, number>();
      const redis: any = {
        get: jest.fn(async (k: string) => store.get(k) ?? null),
        set: jest.fn(async (k: string, v: string) => {
          store.set(k, v);
        }),
        del: jest.fn(async (k: string) => {
          store.delete(k);
          counters.delete(k);
          return 1;
        }),
        incr: jest.fn(async (k: string) => {
          const next = (counters.get(k) ?? 0) + 1;
          counters.set(k, next);
          return next;
        }),
        expire: jest.fn().mockResolvedValue(1),
        incrementWindow: jest.fn(async (k: string) => {
          const next = (counters.get(k) ?? 0) + 1;
          counters.set(k, next);
          return next;
        }),
      };
      const settings: any = {
        getSettings: jest.fn().mockResolvedValue({ otpExpirySeconds: 300 }),
      };

      const otpService = new OtpService(redis, settings);
      const code = await otpService.generateOtp('  Alice@Example.COM  ', 'PASSWORD_RESET');

      const stored = store.get('otp:password_reset:alice@example.com');
      expect(stored).toBeDefined();
      expect(stored).toMatch(/^(?:sha256|hmac256):[a-f0-9]{64}$/);
      expect(stored).not.toContain(code);

      // Case-insensitive validation succeeds
      await expect(
        otpService.validateOtp('ALICE@example.com', code, 'PASSWORD_RESET'),
      ).resolves.toBe(true);

      // Exceeding per-identifier generation rate limit throws TOO_MANY_REQUESTS
      for (let i = 0; i < 4; i++) {
        await otpService.generateOtp('alice@example.com', 'PASSWORD_RESET');
      }
      await expect(
        otpService.generateOtp('alice@example.com', 'PASSWORD_RESET'),
      ).rejects.toThrow(CommonErrors.TOO_MANY_REQUESTS);
    });
  });

  describe('VULN-02: StorageService folder enforcement & UpdateProductVariantDto', () => {
    it('refuses to delete a file outside the expectedFolder prefix', async () => {
      const config: any = { get: jest.fn().mockReturnValue(undefined) };
      const storage = new StorageService(config);
      await expect(
        storage.delete('/media/vendors/logos/victim.webp', 'products'),
      ).resolves.toBe(0);
    });

    it('rejects unknown imageUrl property on UpdateProductVariantDto with forbidNonWhitelisted', async () => {
      const dto = plainToInstance(UpdateProductVariantDto, {
        name: 'Large',
        imageUrl: '/media/avatars/victim.webp',
      });
      const errors = await validate(dto, {
        whitelist: true,
        forbidNonWhitelisted: true,
      });
      expect(errors.some((e) => e.property === 'imageUrl')).toBe(true);
    });
  });

  describe('VULN-04: Order authorization requires explicit ADMIN permission', () => {
    it('denies an ADMIN without MANAGE_ORDERS or MANAGE_VENDORS', async () => {
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({
            permissions: [Permission.VIEW_STATISTICS],
          }),
        },
      };
      const helper = new OrderAuthorizationHelper(prisma);
      await expect(
        helper.canManageOrders('admin-1', Role.ADMIN),
      ).resolves.toBe(false);
    });
  });

  describe('VULN-05: Suspended vendor cannot self-unsuspend or self-suspend', () => {
    it('blocks VENDOR_MEMBER from changing status of a SUSPENDED vendor or setting SUSPENDED', async () => {
      const prisma: any = {
        vendor: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'v-1',
            deletedAt: null,
            status: VendorStatus.SUSPENDED,
            slug: 'store-1',
          }),
          update: jest.fn(),
        },
        vendorMember: {
          findUnique: jest.fn().mockResolvedValue({
            role: VendorMemberRole.OWNER,
            branchId: null,
          }),
        },
      };
      const service = new VendorsService(
        prisma,
        {} as any,
        {} as any,
        {} as any,
        { invalidateVendorDetails: jest.fn() } as any,
        {} as any,
        {} as any,
      );

      await expect(
        service.updateStatus('v-1', { status: VendorStatus.OPEN } as any, {
          sub: 'u-owner',
          sid: 's1',
          role: Role.VENDOR_MEMBER,
          verified: true,
        }),
      ).rejects.toThrow(new ForbiddenException(VendorErrors.VENDOR_SUSPENDED));

      prisma.vendor.findUnique.mockResolvedValueOnce({
        id: 'v-1',
        deletedAt: null,
        status: VendorStatus.OPEN,
        slug: 'store-1',
      });
      await expect(
        service.updateStatus('v-1', { status: VendorStatus.SUSPENDED } as any, {
          sub: 'u-owner',
          sid: 's1',
          role: Role.VENDOR_MEMBER,
          verified: true,
        }),
      ).rejects.toThrow(new ForbiddenException(CommonErrors.FORBIDDEN));
      expect(prisma.vendor.update).not.toHaveBeenCalled();
    });
  });

  describe('VULN-06: Multi-vendor cancel isolation', () => {
    it('blocks a vendor from cancelling a multi-vendor order when another vendor has a live portion', async () => {
      const orderRecord = {
        id: 'ord-mv',
        orderNumber: 'ORD-MV',
        status: OrderStatus.ACCEPTED,
        customerId: 'cust-1',
        customer: { userId: 'u-cust' },
        vendorFulfillments: [
          {
            id: 'f-1',
            vendorId: 'v-1',
            vendorBranchId: 'b-1',
            status: OrderVendorFulfillmentStatus.ACCEPTED,
          },
          {
            id: 'f-2',
            vendorId: 'v-2',
            vendorBranchId: 'b-2',
            status: OrderVendorFulfillmentStatus.ACCEPTED,
          },
        ],
        deliveryGroups: [],
      };
      const ordersRepository: any = {
        findById: jest.fn().mockResolvedValue(orderRecord),
        getOrderVendorUserIds: jest.fn().mockResolvedValue(['u-v1', 'u-v2']),
      };
      const prisma: any = {
        orderDeliveryGroup: { findMany: jest.fn().mockResolvedValue([]) },
        vendorMember: {
          findMany: jest.fn().mockResolvedValue([
            { vendorId: 'v-1', role: VendorMemberRole.OWNER, branchId: null },
          ]),
        },
      };

      const service = new OrderCancellationService(
        ordersRepository,
        prisma,
        new OrderAuthorizationHelper(prisma),
        { emit: jest.fn() } as any,
      );

      await expect(
        service.cancelOrder(
          { sub: 'u-v1', sid: 's1', role: Role.VENDOR_MEMBER, verified: true },
          'ord-mv',
          'Out of stock',
        ),
      ).rejects.toThrow(
        new ForbiddenException(OrderErrors.NOT_AUTHORIZED_VENDOR),
      );
    });
  });

  describe('VULN-07: Strip unit price ceil floor & product validation', () => {
    it('rejects creating a sellByStrip product whose basePrice is below stripsPerPackage', async () => {
      const prisma: any = {
        vendor: { findFirst: jest.fn().mockResolvedValue({ id: 'v-1' }) },
        product: { create: jest.fn() },
      };
      const service = new ProductsService(
        prisma,
        {} as any,
        {} as any,
        {} as any,
      );

      await expect(
        service.create('v-1', {
          name: 'Panadol',
          sellByStrip: true,
          stripsPerPackage: 3,
          basePrice: 2,
          hasVariants: false,
        } as any),
      ).rejects.toThrow(
        new BadRequestException(ProductErrors.STRIP_PRICE_TOO_LOW),
      );
      expect(prisma.product.create).not.toHaveBeenCalled();
    });
  });

  describe('VULN-08: Chat offer single-use, freshness & quantity cap', () => {
    it('rejects already-redeemed and over-quantity chat offer messages in CartService.addItem', async () => {
      const prisma: any = {
        customer: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ id: 'cust-1', userId: 'u-1', canOrder: true }),
        },
        message: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'msg-1',
            type: MessageType.PRODUCT,
            deletedAt: null,
            createdAt: new Date(),
            sender: {
              role: Role.VENDOR_MEMBER,
              vendorMemberships: [{ vendorId: 'v-1' }],
            },
            metadata: {
              product: {
                name: 'Custom Cake',
                price: 200,
                maxQuantity: 1,
              },
              redeemedAt: '2026-12-01T00:00:00.000Z',
            },
            conversation: {
              vendorId: 'v-1',
              participants: [{ userId: 'u-1' }],
            },
          }),
        },
      };
      const cartService = new CartService(prisma, {
        getSettings: jest.fn().mockResolvedValue({}),
      } as any);

      await expect(
        cartService.addItem('u-1', 'v-1', {
          offerMessageId: 'msg-1',
          quantity: 1,
        } as any),
      ).rejects.toThrow(
        new BadRequestException(CartErrors.OFFER_ALREADY_REDEEMED),
      );

      prisma.message.findUnique.mockResolvedValueOnce({
        id: 'msg-2',
        type: MessageType.PRODUCT,
        deletedAt: null,
        createdAt: new Date(),
        sender: {
          role: Role.VENDOR_MEMBER,
          vendorMemberships: [{ vendorId: 'v-1' }],
        },
        metadata: {
          product: {
            name: 'Custom Cake',
            price: 200,
            maxQuantity: 1,
          },
        },
        conversation: {
          vendorId: 'v-1',
          participants: [{ userId: 'u-1' }],
        },
      });

      await expect(
        cartService.addItem('u-1', 'v-1', {
          offerMessageId: 'msg-2',
          quantity: 5,
        } as any),
      ).rejects.toThrow(
        new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED),
      );
    });
  });

  describe('VULN-09: Post-payment MOBILE_WALLET assist preserves upfrontAmount', () => {
    it('sets upfrontAmount to prior paid total so only assistFee is collected as cash at the door', async () => {
      const orderUpdate = jest.fn().mockResolvedValue({});
      const tx: any = {
        $executeRaw: jest.fn().mockResolvedValue(1),
        orderDeliveryGroup: {
          updateMany: jest.fn().mockResolvedValue({ count: 1 }),
        },
        order: {
          findUnique: jest.fn().mockResolvedValue({
            paymentMethod: PaymentMethod.MOBILE_WALLET,
            paymentStatus: PaymentStatus.COMPLETED,
            grandTotal: 250,
            upfrontAmount: 0,
          }),
          update: orderUpdate,
        },
      };
      const prisma: any = {
        customer: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ id: 'cust-1', userId: 'u-cust' }),
        },
        order: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'ord-1',
            customerId: 'cust-1',
            orderNumber: 'ORD-1',
            status: OrderStatus.DRIVER_ASSIGNED,
            paymentMethod: PaymentMethod.MOBILE_WALLET,
            paymentStatus: PaymentStatus.COMPLETED,
            grandTotal: 250,
            upfrontAmount: 0,
          }),
        },
        orderDeliveryGroup: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'grp-1',
            orderId: 'ord-1',
            status: 'DRIVER_ASSIGNED',
            assistDriverId: 'drv-assist',
            assistFee: 30,
            assistCustomerApproved: null,
            primaryDriverId: 'drv-primary',
          }),
        },
        driver: { findUnique: jest.fn().mockResolvedValue({ userId: 'u-drv' }) },
        $transaction: jest.fn((fn: (t: any) => Promise<any>) => fn(tx)),
      };
      const service = new DriverAssistService(
        prisma,
        { emit: jest.fn() } as any,
        { getSettings: jest.fn() } as any,
        { clearOffer: jest.fn() } as any,
        {} as any,
      );

      await service.customerDecideAssist(
        { sub: 'u-cust', sid: 's1', role: Role.CUSTOMER, verified: true },
        'ord-1',
        'grp-1',
        true,
      );

      expect(orderUpdate).toHaveBeenCalledWith({
        where: { id: 'ord-1' },
        data: expect.objectContaining({
          grandTotal: { increment: 30 },
          upfrontAmount: 250,
        }),
      });
    });
  });

  describe('VULN-10: Public vendor/product endpoints strip sensitive fields & inactive items', () => {
    it('strips walletBalance, commissionRate, isContracted, taxId, and _count on public findOne', async () => {
      const rawVendor = {
        id: 'v-1',
        storeName: 'Store A',
        slug: 'store-a',
        status: VendorStatus.OPEN,
        walletBalance: 45000,
        commissionRate: 12,
        isContracted: true,
        taxId: 'TAX-999',
        _count: { orderFulfillments: 842 },
        branches: [
          {
            id: 'b-1',
            name: 'Main',
            isOpen: true,
            is24Hours: true,
            isScheduleActive: false,
            workingHours: null,
            commissionRate: 15,
            isContracted: true,
          },
        ],
      };
      const cache: any = {
        getOrSetVendorDetailsById: jest.fn().mockResolvedValue(rawVendor),
      };
      const service = new VendorsService(
        { vendorMember: { findUnique: jest.fn().mockResolvedValue(null) } } as any,
        {} as any,
        {} as any,
        {} as any,
        cache,
        {} as any,
        { getPricingContext: jest.fn().mockResolvedValue({}) } as any,
      );

      const publicRes: any = await service.findOne('v-1', undefined, {
        sanitizePublic: true,
      });
      expect(publicRes.walletBalance).toBeUndefined();
      expect(publicRes.commissionRate).toBeUndefined();
      expect(publicRes.isContracted).toBeUndefined();
      expect(publicRes.taxId).toBeUndefined();
      expect(publicRes._count).toBeUndefined();
      expect(publicRes.branches[0].commissionRate).toBeUndefined();
      expect(publicRes.branches[0].isContracted).toBeUndefined();

      const adminRes: any = await service.findOne('v-1', undefined, {
        sanitizePublic: true,
        actor: {
          sub: 'sa-1',
          sid: 's1',
          role: Role.SUPER_ADMIN,
          verified: true,
        },
      });
      expect(adminRes.walletBalance).toBe(45000);
      expect(adminRes.commissionRate).toBe(12);
    });
  });

  describe('VULN-11: Removed vendor member is pruned from vendor chats', () => {
    it('prunes conversationParticipant rows and emits eviction events on removeMember', async () => {
      const deleteManyParticipants = jest.fn().mockResolvedValue({ count: 2 });
      const tx: any = {
        $executeRaw: jest.fn(),
        vendorMember: {
          findFirst: jest.fn().mockResolvedValue({
            id: 'm-1',
            vendorId: 'v-1',
            userId: 'u-fired',
            role: VendorMemberRole.STAFF,
            branchId: null,
          }),
          findMany: jest.fn().mockResolvedValue([]),
          delete: jest.fn().mockResolvedValue({}),
        },
        conversationParticipant: {
          findMany: jest
            .fn()
            .mockResolvedValue([{ conversationId: 'conv-1' }, { conversationId: 'conv-2' }]),
          deleteMany: deleteManyParticipants,
        },
      };
      const prisma: any = {
        $transaction: jest.fn((cb: (t: any) => Promise<any>) => cb(tx)),
      };
      const eventEmitter: any = { emit: jest.fn() };
      const service = new VendorMembersService(prisma, eventEmitter);

      await service.removeMember('v-1', 'm-1', 'u-owner', VendorMemberRole.OWNER);

      expect(deleteManyParticipants).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({ userId: 'u-fired' }),
        }),
      );
      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.CHAT_CONVERSATION_CLOSED,
        new ChatConversationClosedEvent('conv-1', ['u-fired'], 'system'),
      );
      expect(eventEmitter.emit).toHaveBeenCalledWith(
        EVENTS.CHAT_CONVERSATION_CLOSED,
        new ChatConversationClosedEvent('conv-2', ['u-fired'], 'system'),
      );
    });
  });

  describe('VULN-12: Driver register role guard & shift booking eligibility', () => {
    it('blocks non-CUSTOMER and active-order customers from registering as driver', async () => {
      const repo: any = {
        findByUserId: jest.fn().mockResolvedValue(null),
        updateUserRole: jest.fn(),
        create: jest.fn(),
      };
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-owner',
            role: Role.VENDOR_MEMBER,
            isBanned: false,
            deletedAt: null,
            vendorMemberships: [{ id: 'vm-1' }],
            customer: null,
          }),
        },
        order: { count: jest.fn().mockResolvedValue(0) },
      };
      const service = new DriversService(
        repo,
        {} as any,
        { emit: jest.fn() } as any,
        prisma,
      );

      await expect(
        service.register('u-owner', { name: 'Owner' } as any),
      ).rejects.toThrow(new ForbiddenException(CommonErrors.FORBIDDEN));

      prisma.user.findUnique.mockResolvedValueOnce({
        id: 'u-cust',
        role: Role.CUSTOMER,
        isBanned: false,
        deletedAt: null,
        vendorMemberships: [],
        customer: { id: 'c-1' },
      });
      prisma.order.count.mockResolvedValueOnce(1);

      await expect(
        service.register('u-cust', { name: 'Cust' } as any),
      ).rejects.toThrow(
        new ConflictException(OrderErrors.MAX_ACTIVE_ORDERS_REACHED),
      );
      expect(repo.updateUserRole).not.toHaveBeenCalled();
    });

    it('blocks unapproved, suspended, and debt-locked drivers from booking shifts or joining waitlists', async () => {
      const prisma: any = {
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'd-1',
            userId: 'u-d1',
            isApproved: false,
            status: DriverStatus.OFFLINE,
            hasUnpaidCommission: false,
            deletedAt: null,
          }),
        },
      };
      const settings: any = {
        getSettings: jest.fn().mockResolvedValue({ driverShiftsEnabled: true }),
      };
      const shifts = new DriverShiftsService(prisma, settings, { emit: jest.fn() } as any);
      const swapWaitlist = new DriverShiftSwapWaitlistService(
        prisma,
        settings,
        { emit: jest.fn() } as any,
      );

      await expect(
        shifts.bookWeeklyShifts('u-d1', { shiftPoolIds: ['p1', 'p2', 'p3', 'p4', 'p5', 'p6'] }),
      ).rejects.toThrow(new ForbiddenException(DriverErrors.NOT_APPROVED));

      prisma.driver.findUnique.mockResolvedValueOnce({
        id: 'd-2',
        userId: 'u-d2',
        isApproved: true,
        status: DriverStatus.SUSPENDED,
        hasUnpaidCommission: false,
        deletedAt: null,
      });
      await expect(
        swapWaitlist.joinWaitlist('u-d2', 'pool-1'),
      ).rejects.toThrow(new ForbiddenException(DriverErrors.ACCOUNT_SUSPENDED));

      prisma.driver.findUnique.mockResolvedValueOnce({
        id: 'd-3',
        userId: 'u-d3',
        isApproved: true,
        status: DriverStatus.OFFLINE,
        hasUnpaidCommission: true,
        deletedAt: null,
      });
      await expect(
        swapWaitlist.acceptSwap('u-d3', 'swap-1'),
      ).rejects.toThrow(new BadRequestException(DriverErrors.ACCOUNT_SUSPENDED));
    });
  });

  describe('VULN-13: DRIVER_MANAGER zone/assignment scope & wallet lock sync', () => {
    it('blocks a regional DRIVER_MANAGER from generating or terminating shift pools outside their zone', async () => {
      const prisma: any = {
        driverManager: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'dm-1',
            zoneId: 'zone-cairo',
            manageAllDrivers: false,
          }),
        },
        shiftPool: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ id: 'pool-alex', zoneId: 'zone-alex' }),
        },
      };
      const poolsService = new DriverShiftPoolsService(prisma, {
        getSettings: jest.fn(),
      } as any);
      const mgrActor = {
        sub: 'u-mgr',
        sid: 's1',
        role: Role.DRIVER_MANAGER,
        verified: true,
      };

      await expect(
        poolsService.generateShiftPools(
          {
            startDate: '2026-12-10',
            endDate: '2026-12-10',
            startTime: '09:00',
            endTime: '17:00',
            maxDrivers: 5,
            zoneId: 'zone-alex',
          } as any,
          mgrActor,
        ),
      ).rejects.toThrow(new ForbiddenException(CommonErrors.FORBIDDEN));

      await expect(
        poolsService.terminateShiftPool('pool-alex', mgrActor),
      ).rejects.toThrow(new ForbiddenException(CommonErrors.FORBIDDEN));
    });

    it('blocks a regional DRIVER_MANAGER from deciding assist requests for unassigned drivers', async () => {
      const prisma: any = {
        driverAssistRequest: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'req-1',
            driverId: 'drv-other',
            status: DriverAssistRequestStatus.PENDING,
            driver: { id: 'drv-other', userId: 'u-other' },
          }),
        },
        driverManager: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'dm-1',
            zoneId: 'zone-cairo',
            manageAllDrivers: false,
          }),
        },
        driverManagerAssignment: {
          findUnique: jest.fn().mockResolvedValue(null),
        },
      };
      const service = new DriverAssistService(
        prisma,
        { emit: jest.fn() } as any,
        { getSettings: jest.fn() } as any,
        { clearOffer: jest.fn() } as any,
        {} as any,
      );

      await expect(
        service.decide(
          'req-1',
          { sub: 'u-mgr', sid: 's1', role: Role.DRIVER_MANAGER, verified: true },
          { status: DriverAssistRequestStatus.APPROVED },
        ),
      ).rejects.toThrow(new ForbiddenException(CommonErrors.FORBIDDEN));
    });

    it('synchronizes hasUnpaidCommission on manual driver wallet adjustments', async () => {
      const driverUpdate = jest
        .fn()
        .mockResolvedValueOnce({ walletBalance: -100 })
        .mockResolvedValueOnce({});
      const tx: any = {
        $queryRaw: jest.fn().mockResolvedValue([
          {
            walletBalance: 0,
            status: DriverStatus.ONLINE,
            hasUnpaidCommission: false,
            ordersSinceSettlement: 10,
            userId: 'u-drv',
          },
        ]),
        platformSetting: {
          findFirst: jest.fn().mockResolvedValue({
            maxNegativeDriverBalance: 500,
            driverSettlementOrderThreshold: 10,
          }),
        },
        driver: { update: driverUpdate },
        driverWalletTransaction: {
          findUnique: jest.fn().mockResolvedValue(null),
          create: jest.fn().mockResolvedValue({ id: 'tx-1' }),
        },
      };
      const prisma: any = {
        driver: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'drv-1',
            userId: 'u-drv',
            walletBalance: 0,
            ordersSinceSettlement: 10,
            hasUnpaidCommission: false,
          }),
        },
        platformSetting: {
          findFirst: jest.fn().mockResolvedValue({
            maxNegativeDriverBalance: 500,
          }),
        },
        $transaction: jest.fn((cb: (t: any) => Promise<any>) => cb(tx)),
      };
      const wallet = new WalletService(
        prisma,
        { emit: jest.fn() } as any,
        {} as any,
        {} as any,
      );

      await wallet.processDriverTransaction('drv-1', {
        type: 'PENALTY',
        amount: 100,
      });

      expect(driverUpdate).toHaveBeenNthCalledWith(2, {
        where: { id: 'drv-1' },
        data: { hasUnpaidCommission: true },
      });
    });
  });

  describe('VULN-15: ConfirmPaymentDto requires real boolean', () => {
    it('rejects string "false" on ConfirmPaymentDto.received', async () => {
      const dto = plainToInstance(ConfirmPaymentDto, {
        received: 'false',
      });
      const errors = await validate(dto);
      expect(errors.some((e) => e.property === 'received')).toBe(true);

      const validDto = plainToInstance(ConfirmPaymentDto, {
        received: false,
      });
      const validErrors = await validate(validDto);
      expect(validErrors).toHaveLength(0);
    });
  });

  describe('VULN-16: Fail-closed Redis revocation & Cluster-safe multi-key del', () => {
    it('falls back to PostgreSQL when Redis throws and rejects banned users', async () => {
      const config: any = { getOrThrow: jest.fn().mockReturnValue('secret') };
      const redis: any = {
        getStrict: jest.fn().mockRejectedValue(new Error('Redis down')),
      };
      const prisma: any = {
        user: {
          findUnique: jest.fn().mockResolvedValue({
            id: 'u-banned',
            isBanned: true,
            deletedAt: null,
            role: Role.CUSTOMER,
            permissions: [],
          }),
        },
        session: { findUnique: jest.fn() },
      };

      const strategy = new JwtStrategy(config, redis, prisma);
      await expect(
        strategy.validate({
          sub: 'u-banned',
          sid: 's-1',
          role: Role.CUSTOMER,
          verified: true,
        }),
      ).rejects.toThrow(new UnauthorizedException(AuthErrors.BANNED));
    });

    it('deletes multiple keys individually in RedisService.del to avoid CROSSSLOT errors', async () => {
      const delMock = jest.fn().mockResolvedValue(1);
      const service = new RedisService({ get: jest.fn() } as any);
      (service as any).client = { del: delMock };

      await service.del('banned:user:u1', 'revoked:user:u1');
      expect(delMock).toHaveBeenCalledTimes(2);
      expect(delMock).toHaveBeenNthCalledWith(1, 'banned:user:u1');
      expect(delMock).toHaveBeenNthCalledWith(2, 'revoked:user:u1');
    });
  });

  describe('Concurrent Order Placement: sorted stock locking & transient tx retry', () => {
    it('acquires variant and product stock locks in deterministic sorted ID order to prevent AB-BA deadlocks', async () => {
      const updatedIds: string[] = [];
      const tx: any = {
        $executeRaw: jest.fn((_strings: TemplateStringsArray, ...values: unknown[]) => {
          // values[1] is the variantId/productId in `SET stock = stock - ${qty} WHERE id = ${id}`
          updatedIds.push(String(values[1]));
          return Promise.resolve(1);
        }),
      };

      const stockService = new StockService();
      await stockService.decrementForItems(tx, [
        {
          productId: 'prod-z',
          variantId: null,
          quantity: 1,
          selectedUnit: 'package',
          product: { hasVariants: false, tracksStock: true, sellByStrip: false, stripsPerPackage: null },
        },
        {
          productId: 'prod-a',
          variantId: null,
          quantity: 1,
          selectedUnit: 'package',
          product: { hasVariants: false, tracksStock: true, sellByStrip: false, stripsPerPackage: null },
        },
        {
          productId: 'prod-m',
          variantId: null,
          quantity: 1,
          selectedUnit: 'package',
          product: { hasVariants: false, tracksStock: true, sellByStrip: false, stripsPerPackage: null },
        },
      ]);

      expect(updatedIds).toEqual(['prod-a', 'prod-m', 'prod-z']);
    });

    it('retries transient Postgres deadlock (40P01) but does not retry business errors', async () => {
      let attempts = 0;
      const result = await runOrderTxWithRetry(async (attempt) => {
        attempts = attempt;
        if (attempt === 1) {
          const err: any = new Error('deadlock detected');
          err.code = '40P01';
          throw err;
        }
        return 'ok';
      });
      expect(result).toBe('ok');
      expect(attempts).toBe(2);

      let businessAttempts = 0;
      await expect(
        runOrderTxWithRetry(async (attempt) => {
          businessAttempts = attempt;
          throw new BadRequestException(OrderErrors.INSUFFICIENT_STOCK);
        }),
      ).rejects.toThrow(new BadRequestException(OrderErrors.INSUFFICIENT_STOCK));
      expect(businessAttempts).toBe(1);
    });

    it('preserves newly added cart items when clearCart runs with an orderedAt cutoff', async () => {
      const deleteItems = jest.fn().mockResolvedValue({ count: 1 });
      const deleteCart = jest.fn().mockResolvedValue({ count: 0 });
      const tx: any = {
        cartItem: {
          deleteMany: deleteItems,
          count: jest.fn().mockResolvedValue(1), // 1 newer item remains
        },
        cart: { deleteMany: deleteCart },
      };
      const prisma: any = {
        customer: {
          findUnique: jest
            .fn()
            .mockResolvedValue({ id: 'cust-1', canOrder: true, coinBalance: 0 }),
        },
        cart: {
          findUnique: jest.fn().mockResolvedValue({ id: 'cart-1' }),
          deleteMany: deleteCart,
        },
        $transaction: jest.fn((cb: (t: any) => Promise<any>) => cb(tx)),
      };
      const cartService = new CartService(prisma, {
        getSettings: jest.fn().mockResolvedValue({}),
      } as any);
      const cutoff = new Date('2026-12-03T10:00:00.000Z');

      await cartService.clearCart('u-1', 'v-1', cutoff);

      expect(deleteItems).toHaveBeenCalledWith({
        where: { cartId: 'cart-1', updatedAt: { lte: cutoff } },
      });
      expect(deleteCart).not.toHaveBeenCalled();
    });
  });
});
