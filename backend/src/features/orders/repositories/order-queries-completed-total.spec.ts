import { OrderStatus } from '@prisma/client';
import { OrderQueriesRepository } from './order-queries.repository';

describe('OrderQueriesRepository.findMany completedTotal', () => {
  const makePrisma = (counts: number[]) => {
    const countMock = jest.fn();
    for (const c of counts) {
      countMock.mockResolvedValueOnce(c);
    }
    return {
      order: {
        findMany: jest.fn().mockResolvedValue([]),
        count: countMock,
      },
    };
  };

  it('returns scoped completedTotal independently of active status filter for vendor orders', async () => {
    const prisma = makePrisma([3, 42]);
    const repo = new OrderQueriesRepository(prisma as any);

    const result = await repo.findMany({
      vendorId: 'vendor-1',
      status: OrderStatus.PENDING,
      page: 1,
      limit: 20,
    });

    expect(result.total).toBe(3);
    expect(result.completedTotal).toBe(42);
    expect(prisma.order.count).toHaveBeenCalledTimes(2);
    // Second count call must still scope to vendor-1 while filtering for DELIVERED portion
    const secondWhere = prisma.order.count.mock.calls[1][0].where;
    expect(JSON.stringify(secondWhere)).toContain('vendor-1');
    expect(JSON.stringify(secondWhere)).toContain('DELIVERED');
  });

  it('reuses total as completedTotal without a duplicate count when status is DELIVERED', async () => {
    const prisma = makePrisma([17]);
    const repo = new OrderQueriesRepository(prisma as any);

    const result = await repo.findMany({
      vendorId: 'vendor-1',
      status: OrderStatus.DELIVERED,
      page: 1,
      limit: 20,
    });

    expect(result.total).toBe(17);
    expect(result.completedTotal).toBe(17);
    expect(prisma.order.count).toHaveBeenCalledTimes(1);
  });

  it('returns completedTotal: 0 on empty driverIdsFilter early return', async () => {
    const prisma = makePrisma([]);
    const repo = new OrderQueriesRepository(prisma as any);

    const result = await repo.findMany({
      driverIds: [],
      page: 1,
      limit: 20,
    });

    expect(result.total).toBe(0);
    expect(result.completedTotal).toBe(0);
    expect(prisma.order.count).not.toHaveBeenCalled();
  });
});
