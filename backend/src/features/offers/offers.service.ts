import {
  BadRequestException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import {
  CreateOfferDto,
  UpdateOfferDto,
} from '../promotions/dto/promotions.dto';
import {
  CommonErrors,
  ProductErrors,
  PromotionErrors,
  VendorVerticalErrors,
} from 'src/common/constants/response.constants';
import { VendorCacheService } from '../vendors/helpers/vendor-cache.service';

const VERTICAL_SELECT = {
  id: true,
  name: true,
  nameAr: true,
  slug: true,
} as const;

@Injectable()
export class OffersService {
  constructor(
    private prisma: PrismaService,
    @Optional() private readonly vendorCache?: VendorCacheService,
  ) {}

  private async ensureVerticalExists(verticalId?: string | null) {
    if (!verticalId) return;
    const vertical = await this.prisma.vendorVertical.findUnique({
      where: { id: verticalId },
      select: { id: true },
    });
    if (!vertical) {
      throw new NotFoundException(VendorVerticalErrors.NOT_FOUND);
    }
  }

  async findAllActive(
    limit = 100,
    filter?: { verticalId?: string; verticalSlug?: string },
  ) {
    const now = new Date();
    const take = Math.min(Math.max(limit, 1), 200);
    const verticalId = filter?.verticalId?.trim() || undefined;
    const verticalSlug = filter?.verticalSlug?.trim() || undefined;
    return this.prisma.offer.findMany({
      where: {
        isActive: true,
        ...(verticalId ? { verticalId } : {}),
        ...(verticalSlug ? { vertical: { slug: verticalSlug } } : {}),
        AND: [
          {
            OR: [{ startDate: null }, { startDate: { lte: now } }],
          },
          {
            OR: [{ endDate: null }, { endDate: { gte: now } }],
          },
          {
            OR: [{ variantId: null }, { variant: { isActive: true } }],
          },
        ],
        product: {
          isActive: true,
          deletedAt: null,
        },
        vendor: {
          deletedAt: null,
          status: { not: 'SUSPENDED' },
        },
      },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }],
      take,
      include: {
        vendor: {
          select: { id: true, storeName: true, storeNameAr: true, logo: true },
        },
        product: {
          select: {
            id: true,
            name: true,
            nameAr: true,
            imageUrl: true,
            basePrice: true,
            comparePrice: true,
            hasVariants: true,
          },
        },
        variant: {
          select: {
            id: true,
            name: true,
            nameAr: true,
            imageUrl: true,
            basePrice: true,
            comparePrice: true,
          },
        },
        vertical: {
          select: VERTICAL_SELECT,
        },
      },
    });
  }

  async findAll(vendorId?: string, limit = 100) {
    const take = Math.min(Math.max(limit, 1), 200);
    return this.prisma.offer.findMany({
      where: vendorId ? { vendorId } : undefined,
      orderBy: { createdAt: 'desc' },
      take,
      include: {
        vendor: {
          select: { id: true, storeName: true, storeNameAr: true, logo: true },
        },
        product: {
          select: {
            id: true,
            name: true,
            nameAr: true,
            imageUrl: true,
            basePrice: true,
            comparePrice: true,
            hasVariants: true,
          },
        },
        variant: {
          select: {
            id: true,
            name: true,
            nameAr: true,
            imageUrl: true,
            basePrice: true,
            comparePrice: true,
          },
        },
        vertical: {
          select: VERTICAL_SELECT,
        },
      },
    });
  }

  async create(dto: CreateOfferDto) {
    const product = await this.prisma.product.findFirst({
      where: { id: dto.productId, deletedAt: null },
      select: {
        id: true,
        vendorId: true,
        sellByStrip: true,
        stripsPerPackage: true,
      },
    });
    if (!product || product.vendorId !== dto.vendorId) {
      throw new NotFoundException(ProductErrors.NOT_FOUND);
    }

    if (dto.offerPrice >= dto.originalPrice) {
      throw new BadRequestException(CommonErrors.VALIDATION_ERROR);
    }

    if (
      product.sellByStrip &&
      Number(product.stripsPerPackage ?? 0) >= 2 &&
      Number(dto.offerPrice) < Number(product.stripsPerPackage)
    ) {
      throw new BadRequestException(ProductErrors.STRIP_PRICE_TOO_LOW);
    }

    if (dto.variantId) {
      const variant = await this.prisma.productVariant.findUnique({
        where: { id: dto.variantId },
      });
      if (!variant || variant.productId !== dto.productId) {
        throw new NotFoundException(ProductErrors.VARIANT_NOT_FOUND);
      }
    }

    await this.ensureVerticalExists(dto.verticalId);

    const offer = await this.prisma.offer.create({
      data: {
        productId: dto.productId,
        variantId: dto.variantId ?? null,
        vendorId: dto.vendorId,
        verticalId: dto.verticalId ?? null,
        originalPrice: dto.originalPrice,
        offerPrice: dto.offerPrice,
        sortOrder: dto.sortOrder,
        startDate: dto.startDate,
        endDate: dto.endDate,
      },
      include: {
        vertical: {
          select: VERTICAL_SELECT,
        },
      },
    });
    await this.vendorCache?.invalidateVendorDetails(offer.vendorId);
    return offer;
  }

  async update(id: string, dto: UpdateOfferDto) {
    const currentOffer = await this.prisma.offer.findUnique({
      where: { id },
      include: {
        product: { select: { sellByStrip: true, stripsPerPackage: true } },
      },
    });
    if (!currentOffer) {
      throw new NotFoundException(PromotionErrors.NOT_FOUND);
    }

    const nextOriginal = dto.originalPrice ?? currentOffer.originalPrice;
    const nextOffer = dto.offerPrice ?? currentOffer.offerPrice;
    if (nextOffer >= nextOriginal) {
      throw new BadRequestException(CommonErrors.VALIDATION_ERROR);
    }

    if (
      (currentOffer as any).product?.sellByStrip &&
      Number((currentOffer as any).product?.stripsPerPackage ?? 0) >= 2 &&
      Number(nextOffer) < Number((currentOffer as any).product.stripsPerPackage)
    ) {
      throw new BadRequestException(ProductErrors.STRIP_PRICE_TOO_LOW);
    }

    if (dto.variantId) {
      const variant = await this.prisma.productVariant.findUnique({
        where: { id: dto.variantId },
      });
      if (!variant || variant.productId !== currentOffer.productId) {
        throw new NotFoundException(ProductErrors.VARIANT_NOT_FOUND);
      }
    }

    if (dto.verticalId !== undefined) {
      await this.ensureVerticalExists(dto.verticalId);
    }

    const updated = await this.prisma.offer.update({
      where: { id },
      data: {
        variantId:
          dto.variantId !== undefined ? (dto.variantId ?? null) : undefined,
        verticalId:
          dto.verticalId !== undefined ? (dto.verticalId ?? null) : undefined,
        originalPrice: dto.originalPrice,
        offerPrice: dto.offerPrice,
        isActive: dto.isActive,
        sortOrder: dto.sortOrder,
        startDate: dto.startDate,
        endDate: dto.endDate,
      },
      include: {
        vertical: {
          select: VERTICAL_SELECT,
        },
      },
    });
    await this.vendorCache?.invalidateVendorDetails(updated.vendorId);
    return updated;
  }

  async remove(id: string) {
    const deleted = await this.prisma.offer.delete({ where: { id } });
    await this.vendorCache?.invalidateVendorDetails(deleted.vendorId);
    return deleted;
  }
}
