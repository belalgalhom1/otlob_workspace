import { OrderQueriesRepository } from './repositories/order-queries.repository';

describe('OrderQueriesRepository date-range filtering (from / to)', () => {
  it('applies inclusive createdAt bounds for date-only and ISO-8601 inputs', async () => {
    const findMany = jest.fn().mockResolvedValue([]);
    const count = jest.fn().mockResolvedValue(0);
    const mockPrisma: any = {
      order: { findMany, count },
      $queryRaw: jest.fn().mockResolvedValue([]),
    };

    const repo = new OrderQueriesRepository(mockPrisma);

    await repo.findMany({
      from: '2026-12-16',
      to: '2026-12-16',
      page: 1,
      limit: 50,
    });

    expect(findMany).toHaveBeenCalledTimes(1);
    const where1 = findMany.mock.calls[0][0].where;
    expect(where1.createdAt).toEqual({
      gte: new Date('2026-12-16T00:00:00.000Z'),
      lte: new Date('2026-12-16T23:59:59.999Z'),
    });

    findMany.mockClear();
    await repo.findMany({
      from: '2026-12-15T22:00:00.000Z',
      to: '2026-12-16T21:59:59.999Z',
      page: 1,
      limit: 50,
    });

    const where2 = findMany.mock.calls[0][0].where;
    expect(where2.createdAt).toEqual({
      gte: new Date('2026-12-15T22:00:00.000Z'),
      lte: new Date('2026-12-16T21:59:59.999Z'),
    });
  });
});
