import { BadRequestException, NotFoundException } from '@nestjs/common';
import { OffersService } from './offers.service';
import {
  CommonErrors,
  VendorVerticalErrors,
} from 'src/common/constants/response.constants';

describe('OffersService (multi-placement offers)', () => {
  const restaurantsVertical = {
    id: 'vert-restaurants',
    name: 'Restaurants',
    nameAr: 'مطاعم',
    slug: 'restaurants',
  };
  const pharmacyVertical = {
    id: 'vert-pharmacy',
    name: 'Pharmacies',
    nameAr: 'صيدليات',
    slug: 'pharmacy',
  };

  function makePrismaMock() {
    return {
      product: {
        findFirst: jest.fn().mockResolvedValue({
          id: 'prod-1',
          vendorId: 'vendor-1',
          sellByStrip: false,
          stripsPerPackage: null,
        }),
      },
      productVariant: {
        findUnique: jest.fn(),
      },
      vendorVertical: {
        findMany: jest.fn(),
      },
      offer: {
        findMany: jest.fn(),
        findUnique: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
        delete: jest.fn(),
      },
    };
  }

  it('creates an offer placed on Home + multiple business types and normalizes response', async () => {
    const prisma = makePrismaMock();
    prisma.vendorVertical.findMany.mockResolvedValue([
      { id: 'vert-restaurants' },
      { id: 'vert-pharmacy' },
    ]);
    prisma.offer.create.mockResolvedValue({
      id: 'offer-1',
      productId: 'prod-1',
      vendorId: 'vendor-1',
      showOnHome: true,
      verticalId: 'vert-restaurants',
      originalPrice: 120,
      offerPrice: 80,
      vertical: restaurantsVertical,
      verticals: [
        { vertical: restaurantsVertical },
        { vertical: pharmacyVertical },
      ],
    });
    const vendorCache = { invalidateVendorDetails: jest.fn() };
    const service = new OffersService(prisma as any, vendorCache as any);

    const created = await service.create({
      productId: 'prod-1',
      vendorId: 'vendor-1',
      originalPrice: 120,
      offerPrice: 80,
      showOnHome: true,
      verticalIds: ['vert-restaurants', 'vert-pharmacy', 'vert-restaurants'],
    });

    expect(prisma.vendorVertical.findMany).toHaveBeenCalledWith({
      where: { id: { in: ['vert-restaurants', 'vert-pharmacy'] } },
      select: { id: true },
    });
    expect(prisma.offer.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          showOnHome: true,
          verticalId: 'vert-restaurants',
          verticals: {
            create: [
              { verticalId: 'vert-restaurants' },
              { verticalId: 'vert-pharmacy' },
            ],
          },
        }),
      }),
    );
    expect(created.showOnHome).toBe(true);
    expect(created.verticalId).toBe('vert-restaurants');
    expect(created.verticalIds).toEqual(['vert-restaurants', 'vert-pharmacy']);
    expect(created.verticals).toEqual([restaurantsVertical, pharmacyVertical]);
    expect(vendorCache.invalidateVendorDetails).toHaveBeenCalledWith('vendor-1');
  });

  it('rejects creating an offer with no display placements (neither Home nor verticals)', async () => {
    const prisma = makePrismaMock();
    const service = new OffersService(prisma as any);

    await expect(
      service.create({
        productId: 'prod-1',
        vendorId: 'vendor-1',
        originalPrice: 120,
        offerPrice: 80,
        showOnHome: false,
        verticalIds: [],
      }),
    ).rejects.toThrow(new BadRequestException(CommonErrors.VALIDATION_ERROR));
    expect(prisma.offer.create).not.toHaveBeenCalled();
  });

  it('throws NotFoundException if any verticalId in verticalIds does not exist', async () => {
    const prisma = makePrismaMock();
    prisma.vendorVertical.findMany.mockResolvedValue([
      { id: 'vert-restaurants' },
    ]);
    const service = new OffersService(prisma as any);

    await expect(
      service.create({
        productId: 'prod-1',
        vendorId: 'vendor-1',
        originalPrice: 120,
        offerPrice: 80,
        showOnHome: true,
        verticalIds: ['vert-restaurants', 'vert-missing'],
      }),
    ).rejects.toThrow(new NotFoundException(VendorVerticalErrors.NOT_FOUND));
    expect(prisma.offer.create).not.toHaveBeenCalled();
  });

  it('supports legacy single verticalId creation (vertical only, showOnHome=false)', async () => {
    const prisma = makePrismaMock();
    prisma.vendorVertical.findMany.mockResolvedValue([
      { id: 'vert-restaurants' },
    ]);
    prisma.offer.create.mockResolvedValue({
      id: 'offer-2',
      productId: 'prod-1',
      vendorId: 'vendor-1',
      showOnHome: false,
      verticalId: 'vert-restaurants',
      originalPrice: 100,
      offerPrice: 70,
      vertical: restaurantsVertical,
      verticals: [{ vertical: restaurantsVertical }],
    });
    const service = new OffersService(prisma as any);

    const created = await service.create({
      productId: 'prod-1',
      vendorId: 'vendor-1',
      originalPrice: 100,
      offerPrice: 70,
      verticalId: 'vert-restaurants',
    });

    expect(prisma.offer.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          showOnHome: false,
          verticalId: 'vert-restaurants',
          verticals: { create: [{ verticalId: 'vert-restaurants' }] },
        }),
      }),
    );
    expect(created.showOnHome).toBe(false);
    expect(created.verticalIds).toEqual(['vert-restaurants']);
  });

  it('updates multi-place offer placements atomically and rejects removing all placements', async () => {
    const prisma = makePrismaMock();
    prisma.offer.findUnique.mockResolvedValue({
      id: 'offer-1',
      productId: 'prod-1',
      vendorId: 'vendor-1',
      showOnHome: false,
      verticalId: 'vert-restaurants',
      originalPrice: 120,
      offerPrice: 80,
      product: { sellByStrip: false, stripsPerPackage: null },
      verticals: [{ verticalId: 'vert-restaurants' }],
    });
    const service = new OffersService(prisma as any);

    // Reject removing all placements
    await expect(
      service.update('offer-1', { showOnHome: false, verticalIds: [] }),
    ).rejects.toThrow(new BadRequestException(CommonErrors.VALIDATION_ERROR));

    // Allow expanding to Home + Restaurants + Pharmacies
    prisma.vendorVertical.findMany.mockResolvedValue([
      { id: 'vert-restaurants' },
      { id: 'vert-pharmacy' },
    ]);
    prisma.offer.update.mockResolvedValue({
      id: 'offer-1',
      productId: 'prod-1',
      vendorId: 'vendor-1',
      showOnHome: true,
      verticalId: 'vert-restaurants',
      originalPrice: 120,
      offerPrice: 80,
      vertical: restaurantsVertical,
      verticals: [
        { vertical: restaurantsVertical },
        { vertical: pharmacyVertical },
      ],
    });

    const updated = await service.update('offer-1', {
      showOnHome: true,
      verticalIds: ['vert-restaurants', 'vert-pharmacy'],
    });

    expect(prisma.offer.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'offer-1' },
        data: expect.objectContaining({
          showOnHome: true,
          verticalId: 'vert-restaurants',
          verticals: {
            deleteMany: {},
            create: [
              { verticalId: 'vert-restaurants' },
              { verticalId: 'vert-pharmacy' },
            ],
          },
        }),
      }),
    );
    expect(updated.showOnHome).toBe(true);
    expect(updated.verticalIds).toEqual(['vert-restaurants', 'vert-pharmacy']);
  });

  it('queries multi-placement offers in findAllActive by verticalId, verticalSlug, and showOnHome', async () => {
    const prisma = makePrismaMock();
    prisma.offer.findMany.mockResolvedValue([
      {
        id: 'offer-multi',
        showOnHome: true,
        verticalId: 'vert-restaurants',
        vertical: restaurantsVertical,
        verticals: [
          { vertical: restaurantsVertical },
          { vertical: pharmacyVertical },
        ],
      },
    ]);
    const service = new OffersService(prisma as any);

    const results = await service.findAllActive(50, {
      verticalId: 'vert-pharmacy',
      verticalSlug: 'pharmacy',
      showOnHome: true,
    });

    expect(prisma.offer.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          isActive: true,
          AND: expect.arrayContaining([
            {
              OR: [
                { verticalId: 'vert-pharmacy' },
                { verticals: { some: { verticalId: 'vert-pharmacy' } } },
              ],
            },
            {
              OR: [
                { vertical: { slug: 'pharmacy' } },
                {
                  verticals: {
                    some: { vertical: { slug: 'pharmacy' } },
                  },
                },
              ],
            },
            { showOnHome: true },
          ]),
        }),
      }),
    );
    expect(results).toHaveLength(1);
    expect(results[0].verticalIds).toEqual(['vert-restaurants', 'vert-pharmacy']);
    expect(results[0].verticals).toEqual([
      restaurantsVertical,
      pharmacyVertical,
    ]);
  });
});
