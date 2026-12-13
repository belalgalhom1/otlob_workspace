import { WalletService } from './wallet.service';
import {
  SettlementLogCategory,
  SettlementLogStatusFilter,
} from './dto/wallet.dto';

describe('WalletService.getSettlementLogs (Super Admin Unified Settlement Log)', () => {
  const makeService = () => {
    const prisma: any = {
      walletTopUpRequest: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'tu-1',
            driverId: 'drv-1',
            amount: 500,
            status: 'APPROVED',
            receiptUrl: 'https://cdn/tu-1.jpg',
            notes: 'Verified transfer',
            reviewedAt: new Date('2026-12-13T10:00:00Z'),
            createdAt: new Date('2026-12-13T09:50:00Z'),
            driver: {
              id: 'drv-1',
              name: 'Ahmed Driver',
              avatar: null,
              user: { id: 'u-d1', name: 'Ahmed Driver', phone: '01011111111', avatar: null },
            },
            platformWallet: { id: 'pw-1', type: 'VODAFONE_CASH', number: '01099999999' },
            approvedBy: { id: 'u-sa', name: 'Super Admin', role: 'SUPER_ADMIN' },
          },
          {
            id: 'tu-2',
            driverId: 'drv-2',
            amount: 300,
            status: 'REJECTED',
            receiptUrl: 'https://cdn/tu-2.jpg',
            notes: 'Unclear receipt',
            reviewedAt: new Date('2026-12-12T15:00:00Z'),
            createdAt: new Date('2026-12-12T14:50:00Z'),
            driver: {
              id: 'drv-2',
              name: 'Omar Driver',
              avatar: null,
              user: { id: 'u-d2', name: 'Omar Driver', phone: '01022222222', avatar: null },
            },
            platformWallet: { id: 'pw-1', type: 'INSTAPAY', number: 'otlob@instapay' },
            approvedBy: { id: 'u-sa', name: 'Super Admin', role: 'SUPER_ADMIN' },
          },
        ]),
      },
      driverWalletTransaction: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'dtx-1',
            driverId: 'drv-1',
            type: 'PAYOUT',
            amount: -200,
            balanceAfter: 100,
            description: 'Weekly payout',
            note: 'Paid in cash',
            referenceId: null,
            orderId: null,
            createdAt: new Date('2026-12-13T08:00:00Z'),
            driver: {
              id: 'drv-1',
              name: 'Ahmed Driver',
              avatar: null,
              user: { id: 'u-d1', name: 'Ahmed Driver', phone: '01011111111', avatar: null },
            },
          },
        ]),
      },
      vendorWalletTransaction: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'vtx-1',
            vendorId: 'v-1',
            type: 'PAYOUT',
            amount: -1500,
            balanceAfter: 250,
            description: 'Monthly vendor settlement',
            referenceId: 'ref-v1',
            orderId: null,
            createdAt: new Date('2026-12-13T09:00:00Z'),
            vendor: {
              id: 'v-1',
              storeName: 'B.Laban',
              storeNameAr: 'بلبن',
              phone: '01033333333',
              logo: null,
            },
          },
        ]),
      },
      driverManagerWalletTransaction: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'mtx-1',
            managerId: 'mgr-1',
            type: 'PAYOUT',
            amount: -450,
            balanceAfter: 50,
            description: 'Zone commission payout',
            receiptUrl: 'https://cdn/mgr-payout.jpg',
            referenceId: null,
            createdAt: new Date('2026-12-13T07:00:00Z'),
            manager: {
              id: 'mgr-1',
              user: { id: 'u-m1', name: 'Khaled Supervisor', phone: '01044444444', avatar: null },
            },
            processedBy: { id: 'u-sa', name: 'Super Admin', role: 'SUPER_ADMIN' },
          },
        ]),
      },
      driver: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'drv-1',
            name: 'Ahmed Driver',
            avatar: null,
            walletBalance: 100, // settled
            hasUnpaidCommission: false,
            ordersSinceSettlement: 0,
            user: { name: 'Ahmed Driver', phone: '01011111111', avatar: null },
          },
          {
            id: 'drv-2',
            name: 'Omar Driver',
            avatar: null,
            walletBalance: -320, // unsettled debtor (topup was rejected)
            hasUnpaidCommission: true,
            ordersSinceSettlement: 6,
            user: { name: 'Omar Driver', phone: '01022222222', avatar: null },
          },
        ]),
      },
      vendor: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 'v-1',
            storeName: 'B.Laban',
            storeNameAr: 'بلبن',
            phone: '01033333333',
            logo: null,
            walletBalance: 250, // settled
          },
          {
            id: 'v-2',
            storeName: 'Alfy Pharmacy',
            storeNameAr: 'صيدلية الألفي',
            phone: '01055555555',
            logo: null,
            walletBalance: -180, // unsettled vendor debtor
          },
        ]),
      },
    };

    const service = new WalletService(
      prisma,
      { emit: jest.fn() } as any,
      {} as any,
      {} as any,
    );
    return { service, prisma };
  };

  it('merges all 4 settlement sources in reverse chronological order with accurate summary totals', async () => {
    const { service, prisma } = makeService();
    const res = await service.getSettlementLogs({});

    expect(res.total).toBe(5);
    expect(res.items.map((i) => i.id)).toEqual([
      'topup:tu-1',
      'vendor_tx:vtx-1',
      'driver_tx:dtx-1',
      'manager_tx:mtx-1',
      'topup:tu-2',
    ]);
    expect(res.summary).toEqual({
      totalCount: 5,
      driverTopUpsApprovedTotal: 500,
      driverTopUpsApprovedCount: 1,
      driverTopUpsRejectedCount: 1,
      driverTopUpsPendingCount: 0,
      vendorPayoutsTotal: 1500,
      driverAdjustmentsTotal: -200,
      driverManagerPayoutsTotal: 450,
      totalOwedAmount: 500, // 320 + 180
      totalSettledAmount: 2450, // 500 + 1500 + 450
    });
    expect(res.debtOverview).toMatchObject({
      totalOwedAmount: 500,
      totalSettledAmount: 2450,
      debtorCount: 2,
      unsettledCount: 2,
      partiallySettledCount: 0,
      settledCount: 2,
    });
    // Debtors sorted highest owed first, then settled accounts
    expect(res.debtOverview.accounts.map((a) => a.entityId)).toEqual([
      'drv-2',
      'v-2',
      'v-1',
      'drv-1',
    ]);
    expect(res.debtOverview.accounts[0]).toMatchObject({
      entityId: 'drv-2',
      owedAmount: 320,
      totalPaid: 0,
      paymentStatus: 'UNSETTLED',
    });
    expect(res.debtOverview.accounts[3]).toMatchObject({
      entityId: 'drv-1',
      owedAmount: 0,
      totalPaid: 500,
      paymentStatus: 'SETTLED',
    });
    // Ensures topup: and settle: transactions are excluded from driverWalletTransaction query
    const driverQuery = JSON.stringify(
      prisma.driverWalletTransaction.findMany.mock.calls[0][0].where,
    );
    expect(driverQuery).toContain('topup:');
    expect(driverQuery).toContain('settle:');
  });

  it('filters by category, status, search query, and paginates cleanly', async () => {
    const { service, prisma } = makeService();

    const vendorOnly = await service.getSettlementLogs({
      category: SettlementLogCategory.VENDOR_SETTLEMENT,
    });
    expect(vendorOnly.total).toBe(1);
    expect(vendorOnly.items[0].entityNameAr).toBe('بلبن');
    expect(prisma.walletTopUpRequest.findMany).not.toHaveBeenCalled();

    const rejectedOnly = await service.getSettlementLogs({
      status: SettlementLogStatusFilter.REJECTED,
    });
    expect(rejectedOnly.total).toBe(1);
    expect(rejectedOnly.items[0].id).toBe('topup:tu-2');

    const bySearch = await service.getSettlementLogs({
      search: 'khaled',
    });
    expect(bySearch.total).toBe(1);
    expect(bySearch.items[0].category).toBe(
      SettlementLogCategory.DRIVER_MANAGER_SETTLEMENT,
    );
    expect(bySearch.items[0].actorName).toBe('Super Admin');

    const page2 = await service.getSettlementLogs({ page: 2, limit: 2 });
    expect(page2.items.length).toBe(2);
    expect(page2.totalPages).toBe(3);
  });
});
