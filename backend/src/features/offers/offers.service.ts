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

const OFFER_PLACEMENTS_INCLUDE = {
  vertical: {
    select: VERTICAL_SELECT,
  },
  verticals: {
    select: {
      vertical: {
        select: VERTICAL_SELECT,
      },
    },
    orderBy: { createdAt: 'asc' as const },
  },
} as const;

@Injectable()
export class OffersService {
  constructor(
    private prisma: PrismaService,
    @Optional() private readonly vendorCache?: VendorCacheService,
  ) {}

  private normalizeVerticalIds(ids?: Array<string | null | undefined> | null) {
    if (!Array.isArray(ids)) return [];
    const seen = new Set<string>();
    const normalized: string[] = [];
    for (const raw of ids) {
      const id = typeof raw === 'string' ? raw.trim() : '';
      if (!id || seen.has(id)) continue;
      seen.add(id);
      normalized.push(id);
    }
    return normalized;
  }

  private async ensureVerticalsExist(verticalIds: string[]) {
    if (verticalIds.length === 0) return;
    const found = await this.prisma.vendorVertical.findMany({
      where: { id: { in: verticalIds } },
      select: { id: true },
    });
    if (found.length !== verticalIds.length) {
      throw new NotFoundException(VendorVerticalErrors.NOT_FOUND);
    }
  }

  private formatOffer<T extends Record<string, any>>(offer: T) {
    const rawLinks = Array.isArray(offer.verticals) ? offer.verticals : [];
    const seen = new Set<string>();
    const verticals: Array<{
      id: string;
      name: string;
      nameAr?: string | null;
      slug: string;
    }> = [];

    for (const link of rawLinks) {
      const v = link?.vertical ?? link;
      if (v && typeof v === 'object' && typeof v.id === 'string' && !seen.has(v.id)) {
        seen.add(v.id);
        verticals.push(v);
      }
    }

    if (
      verticals.length === 0 &&
      offer.vertical &&
      typeof offer.vertical === 'object' &&
      typeof offer.vertical.id === 'string'
    ) {
      seen.add(offer.vertical.id);
      verticals.push(offer.vertical);
    }

    const verticalIds = verticals.map((v) => v.id);
    if (
      verticalIds.length === 0 &&
      typeof offer.verticalId === 'string' &&
      offer.verticalId.trim().length > 0
    ) {
      verticalIds.push(offer.verticalId.trim());
    }

    const primaryVertical = verticals[0] ?? offer.vertical ?? null;
    const showOnHome =
      typeof offer.showOnHome === 'boolean'
        ? offer.showOnHome
        : verticalIds.length === 0;

    return {
      ...offer,
      showOnHome,
      verticalId: primaryVertical?.id ?? offer.verticalId ?? null,
      vertical: primaryVertical,
      verticalIds,
      verticals,
    };
  }

  async findAllActive(
    limit = 100,
    filter?: {
      verticalId?: string;
      verticalSlug?: string;
      showOnHome?: boolean;
    },
  ) {
    const now = new Date();
    const take = Math.min(Math.max(limit, 1), 200);
    const verticalId = filter?.verticalId?.trim() || undefined;
    const verticalSlug = filter?.verticalSlug?.trim() || undefined;
    const showOnHome = filter?.showOnHome;

    const andConditions: any[] = [
      {
        OR: [{ startDate: null }, { startDate: { lte: now } }],
      },
      {
        OR: [{ endDate: null }, { endDate: { gte: now } }],
      },
      {
        OR: [{ variantId: null }, { variant: { isActive: true } }],
      },
    ];

    if (verticalId) {
      andConditions.push({
        OR: [{ verticalId }, { verticals: { some: { verticalId } } }],
      });
    }

    if (verticalSlug) {
      andConditions.push({
        OR: [
          { vertical: { slug: verticalSlug } },
          { verticals: { some: { vertical: { slug: verticalSlug } } } },
        ],
      });
    }

    if (typeof showOnHome === 'boolean') {
      andConditions.push({ showOnHome });
    }

    const offers = await this.prisma.offer.findMany({
      where: {
        isActive: true,
        AND: andConditions,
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
        ...OFFER_PLACEMENTS_INCLUDE,
      },
    });

    return offers.map((offer) => this.formatOffer(offer));
  }

  async findAll(vendorId?: string, limit = 100) {
    const take = Math.min(Math.max(limit, 1), 200);
    const offers = await this.prisma.offer.findMany({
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
        ...OFFER_PLACEMENTS_INCLUDE,
      },
    });

    return offers.map((offer) => this.formatOffer(offer));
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

    const hasMultiPlacementInput =
      dto.showOnHome !== undefined || dto.verticalIds !== undefined;
    const verticalIds = hasMultiPlacementInput
      ? dto.verticalIds !== undefined
        ? this.normalizeVerticalIds(dto.verticalIds)
        : this.normalizeVerticalIds(dto.verticalId ? [dto.verticalId] : [])
      : this.normalizeVerticalIds(dto.verticalId ? [dto.verticalId] : []);
    const showOnHome = hasMultiPlacementInput
      ? (dto.showOnHome ?? verticalIds.length === 0)
      : verticalIds.length === 0;

    if (!showOnHome && verticalIds.length === 0) {
      throw new BadRequestException(CommonErrors.VALIDATION_ERROR);
    }

    await this.ensureVerticalsExist(verticalIds);

    const offer = await this.prisma.offer.create({
      data: {
        productId: dto.productId,
        variantId: dto.variantId ?? null,
        vendorId: dto.vendorId,
        showOnHome,
        verticalId: verticalIds[0] ?? null,
        originalPrice: dto.originalPrice,
        offerPrice: dto.offerPrice,
        sortOrder: dto.sortOrder,
        startDate: dto.startDate,
        endDate: dto.endDate,
        ...(verticalIds.length > 0
          ? {
              verticals: {
                create: verticalIds.map((verticalId) => ({ verticalId })),
              },
            }
          : {}),
      },
      include: {
        ...OFFER_PLACEMENTS_INCLUDE,
      },
    });
    await this.vendorCache?.invalidateVendorDetails(offer.vendorId);
    return this.formatOffer(offer);
  }

  async update(id: string, dto: UpdateOfferDto) {
    const currentOffer = await this.prisma.offer.findUnique({
      where: { id },
      include: {
        product: { select: { sellByStrip: true, stripsPerPackage: true } },
        verticals: { select: { verticalId: true } },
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

    const hasMultiPlacementInput =
      dto.showOnHome !== undefined || dto.verticalIds !== undefined;
    const hasLegacyVerticalInput = dto.verticalId !== undefined;
    const placementsChanged = hasMultiPlacementInput || hasLegacyVerticalInput;

    let nextShowOnHome = currentOffer.showOnHome;
    let nextVerticalIds: string[] = [];

    if (placementsChanged) {
      if (hasMultiPlacementInput) {
        const existingVerticalIds =
          Array.isArray((currentOffer as any).verticals) &&
          (currentOffer as any).verticals.length > 0
            ? (currentOffer as any).verticals.map(
                (v: { verticalId: string }) => v.verticalId,
              )
            : currentOffer.verticalId
              ? [currentOffer.verticalId]
              : [];

        nextVerticalIds =
          dto.verticalIds !== undefined
            ? this.normalizeVerticalIds(dto.verticalIds)
            : this.normalizeVerticalIds(existingVerticalIds);
        nextShowOnHome =
          dto.showOnHome !== undefined
            ? dto.showOnHome
            : currentOffer.showOnHome;
      } else {
        // Legacy single verticalId update: null -> Home only, UUID -> that vertical only
        nextVerticalIds = this.normalizeVerticalIds(
          dto.verticalId ? [dto.verticalId] : [],
        );
        nextShowOnHome = nextVerticalIds.length === 0;
      }

      if (!nextShowOnHome && nextVerticalIds.length === 0) {
        throw new BadRequestException(CommonErrors.VALIDATION_ERROR);
      }

      await this.ensureVerticalsExist(nextVerticalIds);
    }

    const updated = await this.prisma.offer.update({
      where: { id },
      data: {
        variantId:
          dto.variantId !== undefined ? (dto.variantId ?? null) : undefined,
        ...(placementsChanged
          ? {
              showOnHome: nextShowOnHome,
              verticalId: nextVerticalIds[0] ?? null,
              verticals: {
                deleteMany: {},
                ...(nextVerticalIds.length > 0
                  ? {
                      create: nextVerticalIds.map((verticalId) => ({
                        verticalId,
                      })),
                    }
                  : {}),
              },
            }
          : {}),
        originalPrice: dto.originalPrice,
        offerPrice: dto.offerPrice,
        isActive: dto.isActive,
        sortOrder: dto.sortOrder,
        startDate: dto.startDate,
        endDate: dto.endDate,
      },
      include: {
        ...OFFER_PLACEMENTS_INCLUDE,
      },
    });
    await this.vendorCache?.invalidateVendorDetails(updated.vendorId);
    return this.formatOffer(updated);
  }

  async remove(id: string) {
    const deleted = await this.prisma.offer.delete({ where: { id } });
    await this.vendorCache?.invalidateVendorDetails(deleted.vendorId);
    return deleted;
  }
}
