import { NotFoundException } from '@nestjs/common';
import { VendorsService } from './vendors.service';
import {
  CommonSuccess,
  VendorErrors,
} from '../../common/constants/response.constants';

describe('VendorsService permanent deletion & admin listing', () => {
  function buildService() {
    const tx = {
      orderItem: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
      offer: { deleteMany: jest.fn().mockResolvedValue({ count: 0 }) },
      promotion: { deleteMany: jest.fn().mockResolvedValue({ count: 0 }) },
      orderReview: { deleteMany: jest.fn().mockResolvedValue({ count: 0 }) },
      orderVendorFulfillment: {
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
      },
      conversation: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
      supportTicket: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
      auditLog: { updateMany: jest.fn().mockResolvedValue({ count: 0 }) },
      vendorMember: { deleteMany: jest.fn().mockResolvedValue({ count: 0 }) },
      vendor: { delete: jest.fn().mockResolvedValue({ id: 'v-1' }) },
    };

    const prisma: any = {
      vendor: {
        findUnique: jest.fn(),
        findMany: jest.fn().mockResolvedValue([]),
        count: jest.fn().mockResolvedValue(0),
      },
      zone: {
        findMany: jest.fn().mockResolvedValue([]),
      },
      $transaction: jest.fn((fn: (t: any) => Promise<any>) => fn(tx)),
    };
    const storage: any = {
      delete: jest.fn().mockResolvedValue(undefined),
    };
    const platformSettings: any = {
      getSettings: jest.fn().mockResolvedValue({
        baseDeliveryFee: 15,
        pricePerKm: 5,
      }),
    };
    const cacheManager: any = {
      del: jest.fn().mockResolvedValue(undefined),
    };
    const vendorCache: any = {
      invalidateVendorDetails: jest.fn().mockResolvedValue(undefined),
    };

    const service = new VendorsService(
      prisma,
      storage,
      platformSettings,
      cacheManager,
      vendorCache,
    );

    return { service, prisma, tx, storage, vendorCache };
  }

  it('adminFindAll excludes deleted vendors (deletedAt: null)', async () => {
    const { service, prisma } = buildService();

    await service.adminFindAll({ page: 1, limit: 20 });

    expect(prisma.vendor.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ deletedAt: null }),
      }),
    );
    expect(prisma.vendor.count).toHaveBeenCalledWith({
      where: expect.objectContaining({ deletedAt: null }),
    });
  });

  it('permanently deletes a vendor and all dependent data + media assets inside a transaction', async () => {
    const { service, prisma, tx, storage, vendorCache } = buildService();
    prisma.vendor.findUnique.mockResolvedValue({
      id: 'v-1',
      slug: 'adel-alagamy-supermarket',
      logo: 'https://cdn.example/vendors/logos/logo.png',
      coverImage: 'https://cdn.example/vendors/covers/cover.png',
      products: [
        {
          id: 'p-1',
          imageUrl: 'https://cdn.example/products/prod1.png',
          variants: [{ id: 'var-1' }],
        },
      ],
    });

    const result = await service.remove('v-1');

    expect(result).toEqual({ message: CommonSuccess.RESOURCE_DELETED });
    expect(tx.orderItem.updateMany).toHaveBeenCalledWith({
      where: {
        OR: [{ productId: { in: ['p-1'] } }, { variantId: { in: ['var-1'] } }],
      },
      data: { productId: null, variantId: null },
    });
    expect(tx.offer.deleteMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
    });
    expect(tx.promotion.deleteMany).toHaveBeenCalledWith({
      where: {
        OR: [{ vendorId: 'v-1' }, { productId: { in: ['p-1'] } }],
      },
    });
    expect(tx.orderReview.deleteMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
    });
    expect(tx.orderVendorFulfillment.deleteMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
    });
    expect(tx.conversation.updateMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
      data: { vendorId: null },
    });
    expect(tx.supportTicket.updateMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
      data: { vendorId: null },
    });
    expect(tx.auditLog.updateMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
      data: { vendorId: null },
    });
    expect(tx.vendorMember.deleteMany).toHaveBeenCalledWith({
      where: { vendorId: 'v-1' },
    });
    expect(tx.vendor.delete).toHaveBeenCalledWith({ where: { id: 'v-1' } });
    expect(vendorCache.invalidateVendorDetails).toHaveBeenCalledWith(
      'v-1',
      'adel-alagamy-supermarket',
    );
    expect(storage.delete).toHaveBeenCalledTimes(3);
  });

  it('throws NOT_FOUND when vendor does not exist', async () => {
    const { service, prisma } = buildService();
    prisma.vendor.findUnique.mockResolvedValue(null);

    await expect(service.remove('missing-id')).rejects.toThrow(
      new NotFoundException(VendorErrors.NOT_FOUND),
    );
  });
});
