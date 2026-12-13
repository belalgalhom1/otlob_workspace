import { Reflector } from '@nestjs/core';
import {
  Permission,
  Role,
  VendorTransactionType,
  WalletTransactionType,
} from '@prisma/client';
import { ROLES_KEY } from 'src/common/decorators/roles.decorator';
import { PERMISSIONS_KEY } from 'src/common/decorators/permissions.decorator';
import { PlatformTransactionSource } from './dto/wallet.dto';
import { WalletController } from './wallet.controller';
import { WalletService } from './wallet.service';

describe('Platform Recent Transactions (GET /wallet/admin/platform-transactions)', () => {
  const buildPrisma = (overrides?: {
    driverTx?: any[];
    vendorTx?: any[];
    managerTx?: any[];
  }) => {
    return {
      driverWalletTransaction: {
        findMany: jest.fn().mockResolvedValue(overrides?.driverTx ?? []),
      },
      vendorWalletTransaction: {
        findMany: jest.fn().mockResolvedValue(overrides?.vendorTx ?? []),
      },
      driverManagerWalletTransaction: {
        findMany: jest.fn().mockResolvedValue(overrides?.managerTx ?? []),
      },
    } as any;
  };

  const makeService = (prisma: any) =>
    new WalletService(
      prisma,
      {} as any,
      {} as any,
      {} as any,
    );

  it('requires Role.ADMIN and Permission.MANAGE_FINANCE on controller handler', () => {
    const reflector = new Reflector();
    const roles = reflector.get<Role[]>(
      ROLES_KEY,
      WalletController.prototype.getPlatformTransactions,
    );
    const perms = reflector.get<any>(
      PERMISSIONS_KEY,
      WalletController.prototype.getPlatformTransactions,
    );
    expect(roles).toEqual([Role.ADMIN]);
    expect(perms).toBeDefined();
    expect(JSON.stringify(perms)).toContain(Permission.MANAGE_FINANCE);
  });

  it('merges driver, vendor, and driver manager transactions sorted newest first with accurate summary', async () => {
    const prisma = buildPrisma({
      driverTx: [
        {
          id: 'dtx-1',
          driverId: 'drv-1',
          type: WalletTransactionType.DELIVERY_FEE,
          amount: 16,
          balanceAfter: -2,
          description: 'Delivery earnings for ORD-100',
          note: null,
          isManualAdjustment: false,
          orderId: 'ord-100',
          referenceId: null,
          createdAt: new Date('2026-12-08T04:40:00.000Z'),
          driver: {
            id: 'drv-1',
            name: 'أحمد السائق',
            avatar: null,
            user: { id: 'u-1', name: 'أحمد السائق', phone: '01000000001', avatar: null },
          },
          order: { id: 'ord-100', orderNumber: 'ORD-100' },
        },
        {
          id: 'dtx-2',
          driverId: 'drv-1',
          type: WalletTransactionType.PENALTY,
          amount: -2,
          balanceAfter: -18,
          description: 'Bronze penalty',
          note: 'خصم الفئة البرونزية',
          isManualAdjustment: false,
          orderId: 'ord-100',
          referenceId: null,
          createdAt: new Date('2026-12-08T04:42:00.000Z'),
          driver: {
            id: 'drv-1',
            name: 'أحمد السائق',
            avatar: null,
            user: { id: 'u-1', name: 'أحمد السائق', phone: '01000000001', avatar: null },
          },
          order: { id: 'ord-100', orderNumber: 'ORD-100' },
        },
      ],
      vendorTx: [
        {
          id: 'vtx-1',
          vendorId: 'vnd-1',
          type: VendorTransactionType.COMMISSION_DEDUCTION,
          amount: -22,
          balanceAfter: 178,
          description: 'Commission for order ORD-100',
          orderId: 'ord-100',
          referenceId: null,
          createdAt: new Date('2026-12-08T04:41:00.000Z'),
          vendor: {
            id: 'vnd-1',
            storeName: 'Alfy Pharmacy',
            storeNameAr: 'صيدلية الألفي',
            phone: '01111111111',
            logo: null,
          },
          order: { id: 'ord-100', orderNumber: 'ORD-100' },
          fulfillment: {
            vendorBranch: { name: 'Mansoura', nameAr: 'المنصورة' },
          },
        },
      ],
      managerTx: [
        {
          id: 'mtx-1',
          managerId: 'mgr-1',
          type: 'DELIVERY_SHARE',
          amount: 27,
          balanceAfter: 127,
          description: 'Delivery manager share for order ORD-100',
          orderId: 'ord-100',
          referenceId: null,
          createdAt: new Date('2026-12-08T04:43:00.000Z'),
          manager: {
            id: 'mgr-1',
            user: { id: 'u-mgr', name: 'محمود المشرف', phone: '01222222222', avatar: null },
          },
          order: { id: 'ord-100', orderNumber: 'ORD-100' },
          processedBy: null,
        },
      ],
    });

    const service = makeService(prisma);
    const res = await service.getPlatformTransactions({});

    expect(res.total).toBe(4);
    expect(res.items.map((i) => i.id)).toEqual([
      'manager:mtx-1',
      'driver:dtx-2',
      'vendor:vtx-1',
      'driver:dtx-1',
    ]);
    expect(res.items[1].description).toBe('خصم الفئة البرونزية');
    expect(res.items[2].entityNameAr).toBe('صيدلية الألفي');
    expect(res.items[2].branchNameAr).toBe('المنصورة');
    expect(res.summary).toEqual({
      totalCount: 4,
      totalInflow: 43, // 16 + 27
      totalOutflow: 24, // 2 + 22
      netAmount: 19,
      driverCount: 2,
      vendorCount: 1,
      managerCount: 1,
    });
  });

  it('filters by source, transaction type, search query, and paginates properly', async () => {
    const prisma = buildPrisma({
      driverTx: [
        {
          id: 'dtx-a',
          driverId: 'drv-1',
          type: WalletTransactionType.CASH_COLLECTED,
          amount: -108,
          balanceAfter: -108,
          description: 'Cash collected for order ORD-555',
          note: null,
          isManualAdjustment: false,
          orderId: 'ord-555',
          referenceId: null,
          createdAt: new Date('2026-12-08T05:00:00.000Z'),
          driver: {
            id: 'drv-1',
            name: 'كابتن كريم',
            avatar: null,
            user: { id: 'u-1', name: 'كابتن كريم', phone: '010999', avatar: null },
          },
          order: { id: 'ord-555', orderNumber: 'ORD-555' },
        },
        {
          id: 'dtx-b',
          driverId: 'drv-2',
          type: WalletTransactionType.DELIVERY_FEE,
          amount: 20,
          balanceAfter: 20,
          description: 'Delivery fee ORD-556',
          note: null,
          isManualAdjustment: false,
          orderId: 'ord-556',
          referenceId: null,
          createdAt: new Date('2026-12-08T04:00:00.000Z'),
          driver: {
            id: 'drv-2',
            name: 'كابتن علي',
            avatar: null,
            user: { id: 'u-2', name: 'كابتن علي', phone: '010888', avatar: null },
          },
          order: { id: 'ord-556', orderNumber: 'ORD-556' },
        },
      ],
    });

    const service = makeService(prisma);

    // Source = DRIVER should not query vendor or manager tables
    const bySource = await service.getPlatformTransactions({
      source: PlatformTransactionSource.DRIVER,
      type: 'CASH_COLLECTED',
      search: 'ORD-555',
    });
    expect(prisma.vendorWalletTransaction.findMany).not.toHaveBeenCalled();
    expect(prisma.driverManagerWalletTransaction.findMany).not.toHaveBeenCalled();
    expect(bySource.total).toBe(1);
    expect(bySource.items[0].id).toBe('driver:dtx-a');

    // Pagination check
    const page1 = await service.getPlatformTransactions({
      source: PlatformTransactionSource.DRIVER,
      page: 1,
      limit: 1,
    });
    expect(page1.items).toHaveLength(1);
    expect(page1.total).toBe(2);
    expect(page1.totalPages).toBe(2);
    expect(page1.hasMore).toBe(true);
  });
});
