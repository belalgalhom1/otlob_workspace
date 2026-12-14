import { VendorsService } from './vendors.service';

describe('VendorsService strict customer-zone filtering', () => {
  const buildService = (overrides?: {
    prisma?: any;
    locationRepository?: any;
  }) => {
    const prisma: any = overrides?.prisma ?? {
      $queryRaw: jest.fn(),
      vendor: {
        findMany: jest.fn(),
        count: jest.fn(),
      },
      product: {
        findMany: jest.fn(),
      },
      zone: {
        findMany: jest.fn().mockResolvedValue([]),
      },
    };

    const platformSettings: any = {
      getSettings: jest.fn().mockResolvedValue({
        baseDeliveryFee: 15,
        pricePerKm: 5,
        minDeliveryFee: 15,
        maxDeliveryFee: 100,
        minOrderKm: 0,
        minDistanceFixedPrice: 15,
        goldTierBonusPerOrder: 0,
      }),
    };

    const locationRepository: any = overrides?.locationRepository ?? {
      findContainingActiveZone: jest.fn(),
      findClosestActiveZoneId: jest.fn(),
    };

    const service = new VendorsService(
      prisma,
      {} as any,
      platformSettings,
      {} as any,
      undefined,
      locationRepository,
      undefined,
    );

    return { service, prisma, locationRepository };
  };

  describe('findAll', () => {
    it('returns empty list and never falls back to closest zone when customer coordinates are outside all active zones', async () => {
      const { service, prisma, locationRepository } = buildService();
      locationRepository.findContainingActiveZone.mockResolvedValue(null);

      const res = await service.findAll({
        lat: 29.5,
        lng: 30.5,
        page: 1,
        limit: 20,
      } as any);

      expect(res).toEqual({
        vendors: [],
        total: 0,
        page: 1,
        limit: 20,
        totalPages: 0,
      });
      expect(locationRepository.findContainingActiveZone).toHaveBeenCalledWith(
        30.5,
        29.5,
      );
      expect(locationRepository.findClosestActiveZoneId).not.toHaveBeenCalled();
      expect(prisma.$queryRaw).not.toHaveBeenCalled();
      expect(prisma.vendor.findMany).not.toHaveBeenCalled();
    });

    it('returns only vendors with a branch inside the customer zone, strips other-zone branches, and never appends branchless vendors', async () => {
      const { service, prisma, locationRepository } = buildService();
      locationRepository.findContainingActiveZone.mockResolvedValue({
        id: 'zone-a',
      });

      prisma.$queryRaw.mockResolvedValue([
        {
          vendorId: 'v-in-zone',
          branchId: 'b-a',
          branchName: 'Zone A Branch',
          branchNameAr: 'فرع أ',
          branchAddress: 'Zone A Street',
          branchIsOpen: true,
          branchIsContracted: true,
          branchCommissionRate: 10,
          branchWorkingHours: null,
          branchIsScheduleActive: false,
          branchIs24Hours: true,
          branchZoneId: 'zone-a',
          inZone: true,
          distanceKm: 1.4,
        },
      ]);

      prisma.vendor.findMany.mockResolvedValue([
        {
          id: 'v-in-zone',
          storeName: 'Zone A Store',
          storeNameAr: 'متجر أ',
          slug: 'zone-a-store',
          status: 'OPEN',
          rating: 4.8,
          ratingCount: 30,
          vertical: { id: 'vert-1', name: 'Food', nameAr: 'مطاعم', slug: 'restaurant' },
          branches: [
            { id: 'b-a', name: 'Zone A Branch', isOpen: true, zoneId: 'zone-a' },
            { id: 'b-b', name: 'Zone B Branch', isOpen: true, zoneId: 'zone-b' },
          ],
        },
      ]);

      const res = await service.findAll({
        lat: 30.0444,
        lng: 31.2357,
        sortBy: 'rating',
        sortOrder: 'desc',
        page: 1,
        limit: 50,
      } as any);

      expect(prisma.vendor.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            deletedAt: null,
            id: { in: ['v-in-zone'] },
          }),
        }),
      );
      expect(res.total).toBe(1);
      expect(res.vendors).toHaveLength(1);
      expect(res.vendors[0].id).toBe('v-in-zone');
      expect(res.vendors[0].inCustomerZone).toBe(true);
      expect(res.vendors[0].branches).toHaveLength(1);
      expect(res.vendors[0].branches[0].zoneId).toBe('zone-a');
    });

    it('returns empty list when target zone has no vendor branches', async () => {
      const { service, prisma } = buildService();
      prisma.$queryRaw.mockResolvedValue([]);

      const res = await service.findAll({
        zoneId: 'zone-empty',
        page: 1,
        limit: 20,
      } as any);

      expect(res).toEqual({
        vendors: [],
        total: 0,
        page: 1,
        limit: 20,
        totalPages: 0,
      });
      expect(prisma.vendor.findMany).not.toHaveBeenCalled();
    });
  });

  describe('searchDiscovery', () => {
    it('returns empty results when customer coordinates are outside all active zones', async () => {
      const { service, prisma, locationRepository } = buildService();
      locationRepository.findContainingActiveZone.mockResolvedValue(null);

      const res = await service.searchDiscovery({
        search: 'pizza',
        lat: 29.0,
        lng: 30.0,
      } as any);

      expect(res).toEqual({ results: [] });
      expect(prisma.product.findMany).not.toHaveBeenCalled();
      expect(prisma.vendor.findMany).not.toHaveBeenCalled();
    });

    it('restricts product and vendor queries to branches in the customer containing zone', async () => {
      const { service, prisma, locationRepository } = buildService();
      locationRepository.findContainingActiveZone.mockResolvedValue({
        id: 'zone-a',
      });

      prisma.product.findMany.mockResolvedValue([]);
      prisma.vendor.findMany.mockResolvedValue([
        {
          id: 'v-a',
          storeName: 'Pizza Zone A',
          storeNameAr: 'بيتزا أ',
          slug: 'pizza-zone-a',
          status: 'OPEN',
          rating: 4.5,
          ratingCount: 12,
          vertical: { id: 'vert-1', name: 'Food', nameAr: 'مطاعم', slug: 'restaurant' },
          branches: [
            { id: 'b-a', name: 'Branch A', isOpen: true, zoneId: 'zone-a' },
            { id: 'b-b', name: 'Branch B', isOpen: true, zoneId: 'zone-b' },
          ],
        },
      ]);
      prisma.$queryRaw.mockResolvedValue([{ vendorId: 'v-a', distanceKm: 2.1 }]);

      const res = await service.searchDiscovery({
        search: 'pizza',
        lat: 30.0444,
        lng: 31.2357,
      } as any);

      expect(prisma.product.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            vendor: expect.objectContaining({
              branches: { some: { zoneId: 'zone-a' } },
            }),
          }),
        }),
      );
      expect(prisma.vendor.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: expect.objectContaining({
            branches: { some: { zoneId: 'zone-a' } },
          }),
        }),
      );
      expect(res.results).toHaveLength(1);
      expect(res.results[0].id).toBe('v-a');
      expect(res.results[0].inCustomerZone).toBe(true);
      expect(res.results[0].branches).toHaveLength(1);
      expect(res.results[0].branches[0].zoneId).toBe('zone-a');
    });

    it('sorts discovery results by exactDistanceKm even when rounded distanceKm values tie', async () => {
      const { service, prisma, locationRepository } = buildService();
      locationRepository.findContainingActiveZone.mockResolvedValue({
        id: 'zone-a',
      });

      prisma.product.findMany.mockResolvedValue([]);
      prisma.vendor.findMany.mockResolvedValue([
        {
          id: 'v-farther',
          storeName: 'Store Farther',
          storeNameAr: 'متجر أبعد',
          slug: 'store-farther',
          status: 'OPEN',
          rating: 4.5,
          ratingCount: 10,
          vertical: { id: 'vert-1', name: 'Food', nameAr: 'مطاعم', slug: 'restaurant' },
          branches: [
            { id: 'b-1', name: 'Branch 1', isOpen: true, zoneId: 'zone-a' },
          ],
        },
        {
          id: 'v-closer',
          storeName: 'Store Closer',
          storeNameAr: 'متجر أقرب',
          slug: 'store-closer',
          status: 'OPEN',
          rating: 4.5,
          ratingCount: 10,
          vertical: { id: 'vert-1', name: 'Food', nameAr: 'مطاعم', slug: 'restaurant' },
          branches: [
            { id: 'b-2', name: 'Branch 2', isOpen: true, zoneId: 'zone-a' },
          ],
        },
      ]);
      prisma.$queryRaw.mockResolvedValue([
        { vendorId: 'v-farther', distanceKm: 8.04, exactDistanceKm: 8.042 },
        { vendorId: 'v-closer', distanceKm: 7.96, exactDistanceKm: 7.961 },
      ]);

      const res = await service.searchDiscovery({
        search: 'store',
        lat: 30.9995,
        lng: 31.412,
      } as any);

      expect(res.results.map((r: any) => r.id)).toEqual([
        'v-closer',
        'v-farther',
      ]);
      expect(res.results[0].distanceKm).toBe(7.96);
      expect(res.results[1].distanceKm).toBe(8.04);
    });
  });
});
