import {
  Injectable,
  NotFoundException,
  ConflictException,
  ForbiddenException,
  Logger,
  Inject,
  Optional,
} from '@nestjs/common';
import { CACHE_MANAGER } from '@nestjs/cache-manager';
import type { Cache } from 'cache-manager';
import { PrismaService } from 'src/infrastructure/prisma/prisma.service';
import { LocationRepository } from 'src/features/location/location.repository';
import { RoutingService } from 'src/features/location/routing.service';
import { StorageService } from 'src/infrastructure/storage/storage.service';
import { PlatformSettingsService } from 'src/features/platform-settings/platform-settings.service';
import { DeliveryFeeCalculator } from 'src/features/platform-settings/delivery-fee.calculator';
import { VendorCacheService } from './helpers/vendor-cache.service';
import { evaluateBranchEffectiveOpen } from './helpers/vendor-schedule.helper';
import {
  CreateVendorDto,
  UpdateVendorDto,
  UpdateVendorStatusDto,
  QueryVendorsDto,
} from './dto/vendor.dto';
import {
  Permission,
  PlatformSetting,
  Prisma,
  Role,
  VendorStatus,
} from '@prisma/client';
import { randomBytes, randomUUID } from 'crypto';
import type { JwtAccessPayload } from 'src/common/interfaces/jwt-payload.interface';

import {
  CommonErrors,
  CommonSuccess,
  VendorErrors,
} from 'src/common/constants/response.constants';

type VendorDeliveryPricingContext = {
  settings: PlatformSetting;
  zoneBaseFeeById: Map<string, number | null>;
};

@Injectable()
export class VendorsService {
  private readonly logger = new Logger(VendorsService.name);
  private readonly fallbackDeliveryFeeCalculator = new DeliveryFeeCalculator();

  constructor(
    private readonly prisma: PrismaService,
    private readonly storage: StorageService,
    private readonly platformSettings: PlatformSettingsService,
    @Inject(CACHE_MANAGER) private readonly cacheManager: Cache,
    @Optional() private readonly vendorCache?: VendorCacheService,
    @Optional() private readonly locationRepository?: LocationRepository,
    @Optional() private readonly deliveryFeeCalculator?: DeliveryFeeCalculator,
    @Optional() private readonly routingService?: RoutingService,
  ) {}

  // ─── Admin: create ────────────────────────────────────────────────────────

  async create(dto: CreateVendorDto) {
    const base =
      dto.storeName
        .toLowerCase()
        .trim()
        .replace(/[^a-z0-9\s-]/g, '')
        .replace(/\s+/g, '-')
        .replace(/-+/g, '-')
        .slice(0, 80) || 'vendor';

    let slug = base;
    let attempts = 0;

    const settings = await this.platformSettings.getSettings();

    while (attempts < 5) {
      try {
        return await this.prisma.vendor.create({
          data: {
            storeName: dto.storeName,
            storeNameAr: dto.storeNameAr ?? null,
            slug,
            description: dto.description ?? null,
            descriptionAr: dto.descriptionAr ?? null,
            verticalId: dto.verticalId,
            taxId: dto.taxId ?? null,
            commissionRate:
              dto.commissionRate ?? settings.defaultCommissionRate,
            phone: dto.phone ?? null,
            isContracted: dto.isContracted ?? false,
          },
          include: this.vendorIncludes(),
        });
      } catch (error) {
        if (
          error instanceof Prisma.PrismaClientKnownRequestError &&
          error.code === 'P2002'
        ) {
          if (attempts === 4) {
            slug = `${base}-${randomUUID()}`;
          } else {
            slug = `${base}-${randomBytes(3).toString('hex')}`;
          }
          attempts++;
          continue;
        }
        throw error;
      }
    }
    throw new ConflictException(VendorErrors.UNABLE_TO_GENERATE_SLUG);
  }

  /**
   * Resolves the single active zone that strictly covers the customer's
   * coordinates (or uses an explicitly supplied `zoneId`).
   *
   * Never falls back to a nearby/other zone: if the customer's coordinates are
   * outside every active zone, returns `null` so no out-of-zone vendors leak.
   */
  private async resolveContainingActiveZoneId(dto: {
    zoneId?: string;
    lat?: number;
    lng?: number;
  }): Promise<string | null> {
    const explicitZoneId = dto.zoneId?.trim();
    if (explicitZoneId) {
      return explicitZoneId;
    }

    if (dto.lat === undefined || dto.lng === undefined) {
      return null;
    }

    try {
      if (this.locationRepository) {
        const containing =
          await this.locationRepository.findContainingActiveZone(
            dto.lng,
            dto.lat,
          );
        return containing?.id ?? null;
      }

      const containingZoneRows = await this.prisma.$queryRaw<{ id: string }[]>`
        SELECT id FROM zones
        WHERE ST_Covers(
            ST_MakeValid("boundary"),
            ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)
          )
          AND "isActive" = true
        ORDER BY ST_Area("boundary") ASC
        LIMIT 1
      `;
      return containingZoneRows[0]?.id ?? null;
    } catch (err) {
      this.logger.warn(`Containing zone resolution failed: ${err}`);
      return null;
    }
  }

  // ─── Public / member: list ─────────────────────────────────────────────────

  async findAll(dto: QueryVendorsDto) {
    const { page = 1, limit = 20 } = dto;
    const skip = (page - 1) * limit;

    const where: Prisma.VendorWhereInput = { deletedAt: null };

    if (dto.status) where.status = dto.status;
    if (dto.verticalId) where.verticalId = dto.verticalId;
    if (dto.search) {
      where.OR = [
        { storeName: { contains: dto.search, mode: 'insensitive' } },
        { storeNameAr: { contains: dto.search, mode: 'insensitive' } },
      ];
    }

    if (dto.minRating) {
      where.rating = { gte: dto.minRating };
    }

    let vendors: any[] = [];
    let total = 0;

    const hasCoords = dto.lat !== undefined && dto.lng !== undefined;
    const hasZoneFilter = Boolean(dto.zoneId?.trim()) || hasCoords;

    if (hasZoneFilter) {
      // 1. Resolve the customer's exact containing active zone (no fallback to other zones)
      const targetZoneId = await this.resolveContainingActiveZoneId(dto);

      if (!targetZoneId) {
        return {
          vendors: [],
          total: 0,
          page,
          limit,
          totalPages: 0,
        };
      }

      // 2. Fetch best branch per vendor STRICTLY within targetZoneId, ranked by isOpen -> distance
      type NearestBranchRow = {
        vendorId: string;
        branchId: string;
        branchName: string;
        branchNameAr: string | null;
        branchAddress: string;
        branchIsOpen: boolean;
        branchIsContracted: boolean | null;
        branchCommissionRate: number | null;
        branchWorkingHours: Prisma.JsonValue;
        branchIsScheduleActive: boolean;
        branchIs24Hours: boolean;
        branchZoneId: string;
        inZone: boolean;
        branchLng?: number | null;
        branchLat?: number | null;
        exactDistanceKm?: number;
        distanceKm: number;
        roadDurationSeconds?: number | null;
      };

      let nearestBranches: NearestBranchRow[] = [];
      try {
        nearestBranches = await this.prisma.$queryRaw<NearestBranchRow[]>`
          WITH ranked_branches AS (
            SELECT
              vb."vendorId",
              vb.id AS "branchId",
              vb.name AS "branchName",
              vb."nameAr" AS "branchNameAr",
              vb.address AS "branchAddress",
              vb."isOpen" AS "branchIsOpen",
              vb."isContracted" AS "branchIsContracted",
              vb."commissionRate" AS "branchCommissionRate",
              vb."workingHours" AS "branchWorkingHours",
              vb."isScheduleActive" AS "branchIsScheduleActive",
              vb."is24Hours" AS "branchIs24Hours",
              vb."zoneId" AS "branchZoneId",
              true AS "inZone",
              ST_X(vb.location::geometry)::float AS "branchLng",
              ST_Y(vb.location::geometry)::float AS "branchLat",
              ${hasCoords ? Prisma.sql`(ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) / 1000.0)::float` : Prisma.sql`0.0::float`} AS "exactDistanceKm",
              ${hasCoords ? Prisma.sql`ROUND((ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) / 1000.0)::numeric, 2)::float` : Prisma.sql`0.0::float`} AS "distanceKm",
              ROW_NUMBER() OVER (
                PARTITION BY vb."vendorId"
                ORDER BY
                  (CASE WHEN vb."isOpen" = true THEN 0 ELSE 1 END) ASC,
                  ${hasCoords ? Prisma.sql`ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) ASC` : Prisma.sql`vb.id ASC`}
              ) AS rank
            FROM vendor_branches vb
            JOIN vendors v ON v.id = vb."vendorId"
            WHERE v."deletedAt" IS NULL
              AND vb."zoneId" = ${targetZoneId}
          )
          SELECT
            "vendorId",
            "branchId",
            "branchName",
            "branchNameAr",
            "branchAddress",
            "branchIsOpen",
            "branchIsContracted",
            "branchCommissionRate",
            "branchWorkingHours",
            "branchIsScheduleActive",
            "branchIs24Hours",
            "branchZoneId",
            "inZone",
            "branchLng",
            "branchLat",
            "exactDistanceKm",
            "distanceKm"
          FROM ranked_branches
          WHERE rank = 1
          ORDER BY
            "branchIsOpen" DESC,
            "exactDistanceKm" ASC
        `;
      } catch (err) {
        this.logger.warn(`Nearest branch query failed: ${err}`);
        return {
          vendors: [],
          total: 0,
          page,
          limit,
          totalPages: 0,
        };
      }

      if (nearestBranches.length === 0) {
        return {
          vendors: [],
          total: 0,
          page,
          limit,
          totalPages: 0,
        };
      }

      // Enrich with OSRM road driving distances (branch -> customer) when available.
      if (hasCoords && this.routingService) {
        const routableIndices: number[] = [];
        const branchPoints: Array<{ lat: number; lng: number }> = [];
        for (let i = 0; i < nearestBranches.length; i++) {
          const b = nearestBranches[i];
          if (
            typeof b.branchLat === 'number' &&
            typeof b.branchLng === 'number' &&
            Number.isFinite(b.branchLat) &&
            Number.isFinite(b.branchLng)
          ) {
            routableIndices.push(i);
            branchPoints.push({ lat: b.branchLat, lng: b.branchLng });
          }
        }
        if (branchPoints.length > 0) {
          try {
            const roadResults =
              await this.routingService.computeRoadDistancesToDestination(
                branchPoints,
                { lat: dto.lat!, lng: dto.lng! },
              );
            for (let k = 0; k < routableIndices.length; k++) {
              const road = roadResults[k];
              if (road?.isRoadRoute) {
                const branch = nearestBranches[routableIndices[k]];
                branch.exactDistanceKm = road.distanceKm;
                branch.distanceKm = Math.round(road.distanceKm * 100) / 100;
                branch.roadDurationSeconds = road.durationSeconds;
              }
            }
            nearestBranches.sort((a, b) => {
              if (a.branchIsOpen !== b.branchIsOpen) {
                return a.branchIsOpen ? -1 : 1;
              }
              return (
                (a.exactDistanceKm ?? a.distanceKm) -
                (b.exactDistanceKm ?? b.distanceKm)
              );
            });
          } catch (err) {
            this.logger.warn(
              `Road distance enrichment fallback in findAll: ${(err as Error).message}`,
            );
          }
        }
      }

      const inZoneVendorIds = nearestBranches.map((b) => b.vendorId);

      // Fetch ONLY vendors that have a branch in targetZoneId
      const matchingVendors = await this.prisma.vendor.findMany({
        where: {
          ...where,
          id: { in: inZoneVendorIds },
        },
        include: this.vendorIncludes(),
      });

      const vendorMap = new Map(matchingVendors.map((v) => [v.id, v]));

      // Merge sorted in-zone branches with vendor data (never append out-of-zone or branchless vendors)
      const inZoneVendors: any[] = [];
      for (const branch of nearestBranches) {
        const vendor = vendorMap.get(branch.vendorId);
        if (vendor) {
          const inZoneBranches = Array.isArray((vendor as any).branches)
            ? (vendor as any).branches.filter(
                (b: any) => b?.zoneId === targetZoneId,
              )
            : [];
          inZoneVendors.push({
            ...vendor,
            branches: inZoneBranches,
            _proximity: {
              distanceKm: branch.distanceKm,
              exactDistanceKm: branch.exactDistanceKm ?? branch.distanceKm,
              roadDurationSeconds: branch.roadDurationSeconds ?? null,
              inCustomerZone: true,
              closestBranch: {
                id: branch.branchId,
                name: branch.branchName,
                nameAr: branch.branchNameAr,
                address: branch.branchAddress,
                isOpen: branch.branchIsOpen,
                isContracted: branch.branchIsContracted,
                commissionRate: branch.branchCommissionRate,
                workingHours: branch.branchWorkingHours,
                isScheduleActive: branch.branchIsScheduleActive,
                is24Hours: branch.branchIs24Hours,
                zoneId: branch.branchZoneId,
                distanceKm: branch.distanceKm,
              },
            },
          });
          vendorMap.delete(branch.vendorId);
        }
      }

      if (dto.sortBy && dto.sortBy !== 'distance') {
        const dir = dto.sortOrder === 'asc' ? 1 : -1;
        inZoneVendors.sort((a, b) => {
          const av = a[dto.sortBy!];
          const bv = b[dto.sortBy!];
          if (av instanceof Date && bv instanceof Date) {
            return (av.getTime() - bv.getTime()) * dir;
          }
          if (typeof av === 'number' && typeof bv === 'number') {
            return (av - bv) * dir;
          }
          return String(av ?? '').localeCompare(String(bv ?? '')) * dir;
        });
      }

      total = inZoneVendors.length;
      vendors = inZoneVendors.slice(skip, skip + limit);
    } else {
      const orderBy: Prisma.VendorOrderByWithRelationInput = {};
      if (dto.sortBy) {
        orderBy[dto.sortBy] = dto.sortOrder || 'desc';
      } else {
        orderBy.createdAt = 'desc';
      }

      const [v, t] = await Promise.all([
        this.prisma.vendor.findMany({
          where,
          orderBy,
          skip,
          take: limit,
          include: this.vendorIncludes(),
        }),
        this.prisma.vendor.count({ where }),
      ]);
      vendors = v;
      total = t;
    }

    const pricingContext = await this.buildDeliveryPricingContext(vendors);

    return {
      vendors: vendors.map((v) =>
        this.sanitizeVendorForPublic(this.mapVendorForApp(v, pricingContext)),
      ),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  async adminFindAll(dto: QueryVendorsDto) {
    const { page = 1, limit = 20 } = dto;
    const skip = (page - 1) * limit;

    const where: Prisma.VendorWhereInput = { deletedAt: null };

    if (dto.status) where.status = dto.status;
    if (dto.verticalId) where.verticalId = dto.verticalId;
    if (dto.search) {
      where.OR = [
        { storeName: { contains: dto.search, mode: 'insensitive' } },
        { storeNameAr: { contains: dto.search, mode: 'insensitive' } },
      ];
    }

    if (dto.minRating) {
      where.rating = { gte: dto.minRating };
    }

    const orderBy: Prisma.VendorOrderByWithRelationInput = {};
    if (dto.sortBy) {
      orderBy[dto.sortBy] = dto.sortOrder || 'desc';
    } else {
      orderBy.createdAt = 'desc';
    }

    const [vendors, total] = await Promise.all([
      this.prisma.vendor.findMany({
        where,
        orderBy,
        skip,
        take: limit,
        include: this.vendorIncludes(),
      }),
      this.prisma.vendor.count({ where }),
    ]);

    const pricingContext = await this.buildDeliveryPricingContext(vendors);

    return {
      vendors: vendors.map((v) => this.mapVendorForApp(v, pricingContext)),
      total,
      page,
      limit,
      totalPages: Math.ceil(total / limit),
    };
  }

  async findOne(
    id: string,
    branchId?: string,
    options?: { sanitizePublic?: boolean; actor?: JwtAccessPayload },
  ) {
    const cache =
      this.vendorCache ??
      new VendorCacheService(this.prisma, this.cacheManager);
    const mapped = await cache.getOrSetVendorDetailsById(id, async () => {
      const vendor = await this.prisma.vendor.findFirst({
        where: { id, deletedAt: null },
        include: this.vendorDetailsIncludes(),
      });
      if (!vendor) throw new NotFoundException(VendorErrors.NOT_FOUND);
      const pricingContext = await this.buildDeliveryPricingContext([vendor]);
      return this.mapVendorForApp(vendor, pricingContext);
    });
    const scoped = branchId
      ? this.filterVendorMenuForBranch(mapped, branchId)
      : mapped;
    if (
      options?.sanitizePublic &&
      !(await this.canViewVendorInternalFields(options.actor, id))
    ) {
      return this.sanitizeVendorForPublic(scoped);
    }
    return scoped;
  }

  async findBySlug(
    slug: string,
    branchId?: string,
    options?: { sanitizePublic?: boolean; actor?: JwtAccessPayload },
  ) {
    const cache =
      this.vendorCache ??
      new VendorCacheService(this.prisma, this.cacheManager);
    const mapped = await cache.getOrSetVendorDetailsBySlug(slug, async () => {
      const vendor = await this.prisma.vendor.findFirst({
        where: { slug, deletedAt: null },
        include: this.vendorDetailsIncludes(),
      });
      if (!vendor) throw new NotFoundException(VendorErrors.NOT_FOUND);
      const pricingContext = await this.buildDeliveryPricingContext([vendor]);
      return this.mapVendorForApp(vendor, pricingContext);
    });
    const scoped = branchId
      ? this.filterVendorMenuForBranch(mapped, branchId)
      : mapped;
    if (
      options?.sanitizePublic &&
      !(await this.canViewVendorInternalFields(
        options.actor,
        (scoped as { id?: string }).id,
      ))
    ) {
      return this.sanitizeVendorForPublic(scoped);
    }
    return scoped;
  }

  // ─── Admin: update ────────────────────────────────────────────────────────

  async update(id: string, dto: UpdateVendorDto) {
    const vendor = await this.prisma.vendor.findUnique({
      where: { id },
      select: { deletedAt: true, slug: true },
    });
    if (!vendor || vendor.deletedAt)
      throw new NotFoundException(VendorErrors.NOT_FOUND);

    // If storeName changes and no explicit slug change is needed,
    // we do NOT auto-regenerate the slug to avoid breaking existing URLs.
    // Slug is immutable after creation unless the admin explicitly sets it
    // via a dedicated endpoint (not implemented — intentional).

    const updated = await this.prisma.vendor.update({
      where: { id },
      data: {
        ...(dto.storeName !== undefined && { storeName: dto.storeName }),
        ...(dto.storeNameAr !== undefined && { storeNameAr: dto.storeNameAr }),
        ...(dto.description !== undefined && { description: dto.description }),
        ...(dto.descriptionAr !== undefined && {
          descriptionAr: dto.descriptionAr,
        }),
        ...(dto.verticalId !== undefined && { verticalId: dto.verticalId }),
        ...(dto.taxId !== undefined && { taxId: dto.taxId }),
        ...(dto.commissionRate !== undefined && {
          commissionRate: dto.commissionRate,
        }),
        ...(dto.phone !== undefined && { phone: dto.phone }),
        ...(dto.isContracted !== undefined && {
          isContracted: dto.isContracted,
        }),
      },
      include: this.vendorIncludes(),
    });
    await this.invalidateVendorCaches(id, vendor?.slug);
    return updated;
  }

  async searchDiscovery(dto: QueryVendorsDto) {
    const { search, verticalId, limit = 20 } = dto;
    if (!search) return { results: [] };

    const hasCoords = dto.lat !== undefined && dto.lng !== undefined;
    const hasZoneFilter = Boolean(dto.zoneId?.trim()) || hasCoords;
    let targetZoneId: string | null = null;

    if (hasZoneFilter) {
      targetZoneId = await this.resolveContainingActiveZoneId(dto);
      if (!targetZoneId) {
        return { results: [] };
      }
    }

    const branchZoneFilter: Prisma.VendorWhereInput = targetZoneId
      ? { branches: { some: { zoneId: targetZoneId } } }
      : {};

    // 1. Find products matching the search (strictly in customer's zone when location/zone is supplied)
    const products = await this.prisma.product.findMany({
      where: {
        deletedAt: null,
        isActive: true,
        OR: [
          { name: { contains: search, mode: 'insensitive' } },
          { nameAr: { contains: search, mode: 'insensitive' } },
        ],
        vendor: {
          verticalId: verticalId || undefined,
          deletedAt: null,
          rating: dto.minRating ? { gte: dto.minRating } : undefined,
          ...branchZoneFilter,
        },
      },
      take: limit * 2,
      include: {
        variants: {
          where: { isActive: true },
          select: { basePrice: true },
        },
        vendor: {
          include: this.vendorIncludes(),
        },
      },
    });

    // 2. Group by vendor (keep only in-zone branches when zone filtering is active)
    const scopeVendorToZone = (rawVendor: any) => {
      if (!targetZoneId) return rawVendor;
      const inZoneBranches = Array.isArray(rawVendor?.branches)
        ? rawVendor.branches.filter((b: any) => b?.zoneId === targetZoneId)
        : [];
      return {
        ...rawVendor,
        branches: inZoneBranches,
        _proximity: {
          ...(rawVendor?._proximity ?? {}),
          inCustomerZone: true,
        },
      };
    };

    const rawVendorsById = new Map<string, any>();
    for (const p of products) {
      if (!rawVendorsById.has(p.vendorId)) {
        rawVendorsById.set(p.vendorId, scopeVendorToZone(p.vendor));
      }
    }

    // 3. Also find vendors whose name matches the search directly (strictly in customer's zone)
    const directVendors = await this.prisma.vendor.findMany({
      where: {
        deletedAt: null,
        verticalId: verticalId || undefined,
        rating: dto.minRating ? { gte: dto.minRating } : undefined,
        ...branchZoneFilter,
        OR: [
          { storeName: { contains: search, mode: 'insensitive' } },
          { storeNameAr: { contains: search, mode: 'insensitive' } },
        ],
      },
      take: limit,
      include: this.vendorIncludes(),
    });

    for (const v of directVendors) {
      if (!rawVendorsById.has(v.id)) {
        rawVendorsById.set(v.id, scopeVendorToZone(v));
      }
    }

    const pricingContext = await this.buildDeliveryPricingContext(
      Array.from(rawVendorsById.values()),
    );

    const vendorMap = new Map<string, any>();

    for (const p of products) {
      if (!vendorMap.has(p.vendorId)) {
        vendorMap.set(p.vendorId, {
          ...this.sanitizeVendorForPublic(
            this.mapVendorForApp(
              rawVendorsById.get(p.vendorId) ?? p.vendor,
              pricingContext,
            ),
          ),
          matchingProducts: [],
        });
      }
      const minVariantPrice =
        p.hasVariants && p.variants.length > 0
          ? Math.min(...p.variants.map((v) => Number(v.basePrice)))
          : null;
      vendorMap.get(p.vendorId).matchingProducts.push({
        id: p.id,
        name: p.name,
        nameAr: p.nameAr,
        description: p.description,
        price: minVariantPrice ?? p.basePrice,
        hasVariants: p.hasVariants,
        image: p.imageUrl,
        sellByStrip:
          p.vendor.vertical?.slug?.toLowerCase().includes('pharmacy') ||
          p.vendor.vertical?.slug?.toLowerCase().includes('pharmacies') ||
          p.vendor.vertical?.slug?.includes('صيدلي') ||
          false
            ? p.sellByStrip
            : false,
        stripsPerPackage: p.stripsPerPackage,
      });
    }

    for (const v of directVendors) {
      if (!vendorMap.has(v.id)) {
        vendorMap.set(v.id, {
          ...this.sanitizeVendorForPublic(
            this.mapVendorForApp(
              rawVendorsById.get(v.id) ?? v,
              pricingContext,
            ),
          ),
          matchingProducts: [],
        });
      }
    }

    if (hasCoords && vendorMap.size > 0) {
      try {
        const vendorIds = Array.from(vendorMap.keys());
        const zoneCondition = targetZoneId
          ? Prisma.sql`AND vb."zoneId" = ${targetZoneId}`
          : Prisma.empty;
        const branchDistances = await this.prisma.$queryRaw<
          {
            vendorId: string;
            distanceKm: number;
            exactDistanceKm?: number;
            branchLng?: number | null;
            branchLat?: number | null;
          }[]
        >`
          SELECT DISTINCT ON (vb."vendorId")
            vb."vendorId",
            ST_X(vb.location::geometry)::float AS "branchLng",
            ST_Y(vb.location::geometry)::float AS "branchLat",
            (ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) / 1000.0)::float AS "exactDistanceKm",
            ROUND((ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) / 1000.0)::numeric, 2)::float AS "distanceKm"
          FROM vendor_branches vb
          WHERE vb."vendorId" IN (${Prisma.join(vendorIds)})
            ${zoneCondition}
          ORDER BY
            vb."vendorId",
            ST_Distance(vb.location::geography, ST_SetSRID(ST_MakePoint(${dto.lng}, ${dto.lat}), 4326)::geography) ASC
        `;
        const distanceMap = new Map<
          string,
          {
            distanceKm: number;
            exactDistanceKm: number;
            roadDurationSeconds: number | null;
          }
        >(
          branchDistances.map((b) => [
            b.vendorId,
            {
              distanceKm: b.distanceKm,
              exactDistanceKm: b.exactDistanceKm ?? b.distanceKm,
              roadDurationSeconds: null,
            },
          ]),
        );

        if (this.routingService && branchDistances.length > 0) {
          const routableRows = branchDistances.filter(
            (b) =>
              typeof b.branchLat === 'number' &&
              typeof b.branchLng === 'number' &&
              Number.isFinite(b.branchLat) &&
              Number.isFinite(b.branchLng),
          );
          if (routableRows.length > 0) {
            try {
              const roadResults =
                await this.routingService.computeRoadDistancesToDestination(
                  routableRows.map((b) => ({
                    lat: b.branchLat!,
                    lng: b.branchLng!,
                  })),
                  { lat: dto.lat!, lng: dto.lng! },
                );
              for (let k = 0; k < routableRows.length; k++) {
                const road = roadResults[k];
                if (road?.isRoadRoute) {
                  distanceMap.set(routableRows[k].vendorId, {
                    distanceKm: Math.round(road.distanceKm * 100) / 100,
                    exactDistanceKm: road.distanceKm,
                    roadDurationSeconds: road.durationSeconds,
                  });
                }
              }
            } catch (err) {
              this.logger.warn(
                `Road distance enrichment fallback in searchDiscovery: ${(err as Error).message}`,
              );
            }
          }
        }

        const sortedResults = Array.from(vendorMap.values())
          .map((v) => {
            const distEntry = distanceMap.get(v.id);
            if (distEntry !== undefined) {
              const d = distEntry.distanceKm;
              const exactD = distEntry.exactDistanceKm;
              v.distanceKm = d;
              if (targetZoneId) {
                v.inCustomerZone = true;
              }
              const baseMin =
                distEntry.roadDurationSeconds != null &&
                distEntry.roadDurationSeconds > 0
                  ? Math.max(
                      15,
                      Math.round(15 + distEntry.roadDurationSeconds / 60),
                    )
                  : Math.max(15, Math.round(15 + exactD * 2.5));
              const baseMax = baseMin + 10;
              v.deliveryTime = `${baseMin}-${baseMax} دقيقة`;
              v.deliveryTimeEn = `${baseMin}-${baseMax} mins`;
              const zoneId =
                targetZoneId ??
                v.closestBranch?.zoneId ??
                v.branches?.[0]?.zoneId ??
                null;
              const feeFields = this.computeDeliveryFeeFields(
                exactD,
                zoneId,
                pricingContext,
              );
              v.deliveryFeeAmount = feeFields.deliveryFeeAmount;
              v.deliveryFee = feeFields.deliveryFee;
              v.deliveryFeeEn = feeFields.deliveryFeeEn;
            }
            return v;
          })
          .sort((a, b) => {
            const da =
              distanceMap.get(a.id)?.exactDistanceKm ?? a.distanceKm ?? 9999;
            const db =
              distanceMap.get(b.id)?.exactDistanceKm ?? b.distanceKm ?? 9999;
            return da - db;
          });

        return { results: sortedResults };
      } catch (err) {
        this.logger.warn(`Discovery search proximity sorting failed: ${err}`);
      }
    }

    return {
      results: Array.from(vendorMap.values()),
    };
  }

  async updateStatus(
    id: string,
    dto: UpdateVendorStatusDto,
    actor?: JwtAccessPayload,
  ) {
    const vendor = await this.prisma.vendor.findUnique({
      where: { id },
      select: { deletedAt: true, slug: true, status: true },
    });
    if (!vendor || vendor.deletedAt)
      throw new NotFoundException(VendorErrors.NOT_FOUND);

    const canAdminSuspend =
      !actor ||
      actor.role === Role.SUPER_ADMIN ||
      (actor.role === Role.ADMIN &&
        Boolean(actor.permissions?.includes(Permission.MANAGE_VENDORS)));

    if (!canAdminSuspend) {
      if (vendor.status === VendorStatus.SUSPENDED) {
        throw new ForbiddenException(VendorErrors.VENDOR_SUSPENDED);
      }
      if (dto.status === VendorStatus.SUSPENDED) {
        throw new ForbiddenException(CommonErrors.FORBIDDEN);
      }
    }

    const updated = await this.prisma.vendor.update({
      where: { id },
      data: { status: dto.status },
      include: this.vendorIncludes(),
    });
    await this.invalidateVendorCaches(id, vendor?.slug);
    return updated;
  }

  // ─── Admin: logo & cover image ────────────────────────────────────────────

  async uploadLogo(id: string, file: Express.Multer.File) {
    const logo = await this.replaceVendorAsset(id, file, {
      field: 'logo',
      folder: 'vendors/logos',
      label: 'logo',
    });
    return { logo };
  }

  async uploadCover(id: string, file: Express.Multer.File) {
    const coverImage = await this.replaceVendorAsset(id, file, {
      field: 'coverImage',
      folder: 'vendors/covers',
      label: 'cover',
    });
    return { coverImage };
  }

  private async replaceVendorAsset(
    id: string,
    file: Express.Multer.File,
    opts: { field: 'logo' | 'coverImage'; folder: string; label: string },
  ): Promise<string> {
    const vendor = await this.prisma.vendor.findUnique({
      where: { id },
      select: { deletedAt: true, logo: true, coverImage: true, slug: true },
    });
    if (!vendor || vendor.deletedAt)
      throw new NotFoundException(VendorErrors.NOT_FOUND);

    const url = await this.storage.upload(file, opts.folder);
    this.logger.log(`Vendor ${opts.label} uploaded for ${id}: ${url}`);

    await this.prisma.vendor.update({
      where: { id },
      data: { [opts.field]: url },
    });

    // Delete old asset only AFTER successful DB update to prevent orphans on crash
    const previousUrl = vendor[opts.field];
    if (previousUrl) {
      await this.storage.delete(previousUrl, opts.folder).catch((err) => {
        this.logger.warn(
          `Failed to delete old ${opts.label} for vendor ${id}: ${(err as Error).message}`,
        );
      });
    }

    await this.invalidateVendorCaches(id, vendor.slug);
    return url;
  }

  public async invalidateVendorCaches(id: string, slug?: string) {
    if (this.vendorCache) {
      await this.vendorCache.invalidateVendorDetails(id, slug);
      return;
    }
    await new VendorCacheService(
      this.prisma,
      this.cacheManager,
    ).invalidateVendorDetails(id, slug);
  }

  // ─── Admin: permanent delete ──────────────────────────────────────────────

  async remove(id: string) {
    const vendor = await this.prisma.vendor.findUnique({
      where: { id },
      select: {
        id: true,
        slug: true,
        logo: true,
        coverImage: true,
        products: {
          select: {
            id: true,
            imageUrl: true,
            variants: { select: { id: true } },
          },
        },
      },
    });
    if (!vendor) {
      throw new NotFoundException(VendorErrors.NOT_FOUND);
    }

    const productIds = vendor.products.map((p) => p.id);
    const variantIds = vendor.products.flatMap((p) =>
      p.variants.map((v) => v.id),
    );
    const productImages = vendor.products
      .map((p) => p.imageUrl)
      .filter((img): img is string => Boolean(img && img.trim()));

    await this.prisma.$transaction(async (tx) => {
      // Unlink historical OrderItem references before deleting products/variants
      if (productIds.length > 0 || variantIds.length > 0) {
        await tx.orderItem.updateMany({
          where: {
            OR: [
              ...(productIds.length > 0
                ? [{ productId: { in: productIds } }]
                : []),
              ...(variantIds.length > 0
                ? [{ variantId: { in: variantIds } }]
                : []),
            ],
          },
          data: { productId: null, variantId: null },
        });
      }

      // Remove non-cascading vendor-owned records
      await tx.offer.deleteMany({ where: { vendorId: id } });
      await tx.promotion.deleteMany({
        where: {
          OR: [
            { vendorId: id },
            ...(productIds.length > 0
              ? [{ productId: { in: productIds } }]
              : []),
          ],
        },
      });
      await tx.orderReview.deleteMany({ where: { vendorId: id } });
      await tx.orderVendorFulfillment.deleteMany({ where: { vendorId: id } });

      // Detach nullable cross-domain references so history stays intact
      await tx.conversation.updateMany({
        where: { vendorId: id },
        data: { vendorId: null },
      });
      await tx.supportTicket.updateMany({
        where: { vendorId: id },
        data: { vendorId: null },
      });
      await tx.auditLog.updateMany({
        where: { vendorId: id },
        data: { vendorId: null },
      });

      // Remove staff memberships before cascading branches (branchId FK has no onDelete)
      await tx.vendorMember.deleteMany({ where: { vendorId: id } });

      // Hard-delete vendor (cascades branches, categories, products, carts, favorites, stats, wallet ledger)
      await tx.vendor.delete({ where: { id } });
    });

    await this.invalidateVendorCaches(id, vendor.slug);

    // Best-effort cleanup of uploaded media assets
    const assetDeletes: Promise<unknown>[] = [];
    if (vendor.logo) {
      assetDeletes.push(
        this.storage.delete(vendor.logo, 'vendors/logos').catch(() => undefined),
      );
    }
    if (vendor.coverImage) {
      assetDeletes.push(
        this.storage
          .delete(vendor.coverImage, 'vendors/covers')
          .catch(() => undefined),
      );
    }
    for (const img of productImages) {
      assetDeletes.push(
        this.storage.delete(img, 'products').catch(() => undefined),
      );
    }
    if (assetDeletes.length > 0) {
      await Promise.allSettled(assetDeletes);
    }

    return { message: CommonSuccess.RESOURCE_DELETED };
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  private branchPublicSelect() {
    return {
      id: true,
      name: true,
      nameAr: true,
      address: true,
      phone: true,
      isOpen: true,
      isContracted: true,
      commissionRate: true,
      workingHours: true,
      isScheduleActive: true,
      is24Hours: true,
      zoneId: true,
    };
  }

  private vendorIncludes() {
    return {
      vertical: {
        select: {
          id: true,
          name: true,
          nameAr: true,
          slug: true,
          iconUrl: true,
        },
      },
      branches: {
        select: this.branchPublicSelect(),
      },
      _count: {
        select: {
          orderFulfillments: true,
        },
      },
    };
  }

  private vendorDetailsIncludes() {
    return {
      ...this.vendorIncludes(),
      categories: {
        where: { isActive: true },
        orderBy: { sortOrder: Prisma.SortOrder.asc },
        include: {
          branchAvailability: {
            select: { branchId: true },
          },
        },
      },
      products: {
        where: { isActive: true, deletedAt: null },
        include: {
          branchAvailability: {
            select: { branchId: true },
          },
          variants: {
            where: { isActive: true },
            include: {
              optionGroups: {
                include: {
                  options: {
                    where: { isActive: true },
                    orderBy: [
                      { priceAdded: Prisma.SortOrder.asc },
                      { name: Prisma.SortOrder.asc },
                    ],
                  },
                },
              },
            },
            orderBy: [
              { basePrice: Prisma.SortOrder.asc },
              { name: Prisma.SortOrder.asc },
            ],
          },
          optionGroups: {
            include: {
              options: {
                where: { isActive: true },
                orderBy: [
                  { priceAdded: Prisma.SortOrder.asc },
                  { name: Prisma.SortOrder.asc },
                ],
              },
            },
          },
          offers: {
            where: { isActive: true },
            orderBy: [
              { sortOrder: Prisma.SortOrder.asc },
              { createdAt: Prisma.SortOrder.desc },
            ],
            select: {
              id: true,
              variantId: true,
              offerPrice: true,
              originalPrice: true,
              startDate: true,
              endDate: true,
            },
          },
        },
      },
    };
  }

  private mapBranchForApp<
    T extends {
      isOpen?: boolean;
      is24Hours?: boolean | null;
      isScheduleActive?: boolean | null;
      workingHours?: Prisma.JsonValue;
    },
  >(branch: T) {
    const manualIsOpen = branch.isOpen !== false;
    const scheduleEval = evaluateBranchEffectiveOpen({
      isOpen: manualIsOpen,
      is24Hours: branch.is24Hours === true,
      isScheduleActive: branch.isScheduleActive !== false,
      workingHours: branch.workingHours,
    });
    return {
      ...branch,
      isOpen: scheduleEval.isOpen,
      manualIsOpen,
      isClosedBySchedule: scheduleEval.isClosedBySchedule,
    };
  }

  private async buildDeliveryPricingContext(
    vendors: any[],
  ): Promise<VendorDeliveryPricingContext | undefined> {
    if (!this.platformSettings?.getSettings) return undefined;
    try {
      const settings = await this.platformSettings.getSettings();
      if (!settings) return undefined;

      const zoneIds = new Set<string>();
      for (const v of vendors) {
        const closestZoneId = v?._proximity?.closestBranch?.zoneId;
        if (typeof closestZoneId === 'string' && closestZoneId.trim().length > 0) {
          zoneIds.add(closestZoneId);
        }
        if (Array.isArray(v?.branches)) {
          for (const b of v.branches) {
            if (typeof b?.zoneId === 'string' && b.zoneId.trim().length > 0) {
              zoneIds.add(b.zoneId);
            }
          }
        }
      }

      const zoneBaseFeeById = new Map<string, number | null>();
      if (zoneIds.size > 0 && this.prisma?.zone?.findMany) {
        const zones = await this.prisma.zone.findMany({
          where: { id: { in: Array.from(zoneIds) } },
          select: { id: true, baseDeliveryFeeOverride: true },
        });
        for (const z of zones) {
          zoneBaseFeeById.set(
            z.id,
            z.baseDeliveryFeeOverride != null
              ? Number(z.baseDeliveryFeeOverride)
              : null,
          );
        }
      }

      return { settings, zoneBaseFeeById };
    } catch (err) {
      this.logger.warn(
        `Failed to load delivery pricing context for vendors: ${(err as Error).message}`,
      );
      return undefined;
    }
  }

  private computeDeliveryFeeFields(
    distanceKm: number | null,
    zoneId: string | null | undefined,
    pricingContext?: VendorDeliveryPricingContext,
  ): {
    deliveryFeeAmount: number | null;
    deliveryFee: string;
    deliveryFeeEn: string;
  } {
    if (!pricingContext?.settings) {
      return {
        deliveryFeeAmount: null,
        deliveryFee: '',
        deliveryFeeEn: '',
      };
    }

    const zoneBaseDeliveryFeeOverride = zoneId
      ? (pricingContext.zoneBaseFeeById.get(zoneId) ?? null)
      : null;

    const calculator =
      this.deliveryFeeCalculator ?? this.fallbackDeliveryFeeCalculator;
    const breakdown = calculator.calculateCustomerDeliveryBreakdown(
      pricingContext.settings,
      {
        distanceKm: distanceKm != null && Number.isFinite(distanceKm) ? Math.max(0, distanceKm) : 0,
        zoneBaseDeliveryFeeOverride,
        isStandardOrder: true,
      },
    );

    const amount = breakdown.totalFee;
    if (amount <= 0) {
      return {
        deliveryFeeAmount: 0,
        deliveryFee: 'توصيل مجاني',
        deliveryFeeEn: 'Free delivery',
      };
    }

    const formatted = Number.isInteger(amount)
      ? String(amount)
      : amount.toFixed(2);
    return {
      deliveryFeeAmount: amount,
      deliveryFee: `${formatted} ج.م`,
      deliveryFeeEn: `${formatted} EGP`,
    };
  }

  private mapVendorForApp(
    vendor: {
      id: string;
      status: string;
      storeName: string;
      storeNameAr: string | null;
      slug: string;
      description: string | null;
      descriptionAr: string | null;
      coverImage: string | null;
      logo: string | null;
      rating?: number | null;
      ratingCount?: number | null;
      vertical?: { name: string; nameAr: string | null; slug: string } | null;
      branches?: {
        id: string;
        name: string;
        nameAr: string | null;
        address: string;
        phone: string | null;
        isOpen: boolean;
        isContracted?: boolean | null;
        commissionRate?: number | null;
        workingHours?: Prisma.JsonValue;
        isScheduleActive?: boolean;
        is24Hours?: boolean;
        zoneId?: string | null;
      }[];
      products?: {
        id: string;
        name: string;
        nameAr: string | null;
        description: string | null;
        descriptionAr: string | null;
        basePrice: number | null;
        comparePrice?: number | null;
        stock: number | null;
        tracksStock: boolean;
        imageUrl: string | null;
        categoryId: string | null;
        sellByStrip: boolean;
        stripsPerPackage: number | null;
        hasVariants: boolean;
        variants: unknown[];
        optionGroups: unknown[];
        offers?: unknown[];
        branchAvailabilityMode?: string;
        branchAvailability?: unknown[];
      }[];
    },
    pricingContext?: VendorDeliveryPricingContext,
  ) {
    const proximity = (vendor as any)._proximity;
    const distanceKm: number | null =
      proximity?.distanceKm ?? (vendor as any).distanceKm ?? null;
    const exactDistanceKm: number | null =
      proximity?.exactDistanceKm ?? distanceKm;
    const roadDurationSeconds: number | null =
      proximity?.roadDurationSeconds ?? null;
    const inCustomerZone: boolean = proximity?.inCustomerZone ?? false;
    const rawClosestBranch = proximity?.closestBranch ?? null;
    const closestBranch = rawClosestBranch
      ? this.mapBranchForApp(rawClosestBranch)
      : null;

    const rawBranches = Array.isArray((vendor as any).branches)
      ? (vendor as any).branches
      : [];
    const branches = rawBranches.map((b: any) => this.mapBranchForApp(b));

    let status = vendor.status;
    let isClosedBySchedule = false;

    if (vendor.status === 'OPEN') {
      if (branches.length > 0 && branches.every((b: any) => !b.isOpen)) {
        status = 'CLOSED';
        isClosedBySchedule = branches.some((b: any) => b.isClosedBySchedule);
      } else if (branches.length === 0 && closestBranch && !closestBranch.isOpen) {
        status = 'CLOSED';
        isClosedBySchedule = closestBranch.isClosedBySchedule;
      }
    }

    let deliveryTime = '20-30 دقيقة';
    let deliveryTimeEn = '20-30 mins';
    if (roadDurationSeconds !== null && roadDurationSeconds > 0) {
      const baseMin = Math.max(15, Math.round(15 + roadDurationSeconds / 60));
      const baseMax = baseMin + 10;
      deliveryTime = `${baseMin}-${baseMax} دقيقة`;
      deliveryTimeEn = `${baseMin}-${baseMax} mins`;
    } else if (exactDistanceKm !== null && exactDistanceKm > 0) {
      const baseMin = Math.max(15, Math.round(15 + exactDistanceKm * 2.5));
      const baseMax = baseMin + 10;
      deliveryTime = `${baseMin}-${baseMax} دقيقة`;
      deliveryTimeEn = `${baseMin}-${baseMax} mins`;
    }

    const effectiveZoneId: string | null =
      closestBranch?.zoneId ?? branches[0]?.zoneId ?? null;
    const deliveryFeeFields = this.computeDeliveryFeeFields(
      exactDistanceKm,
      effectiveZoneId,
      pricingContext,
    );

    const rawCount = (vendor as any)._count;
    // Map backend fields to what the app expects
    return {
      ...vendor,
      ...(rawCount !== undefined && {
        _count: {
          ...rawCount,
          orders: rawCount.orderFulfillments ?? rawCount.orders ?? 0,
        },
      }),
      status,
      manualStatus: vendor.status,
      isClosedBySchedule,
      id: vendor.id,
      name: vendor.storeName,
      nameAr: vendor.storeNameAr || '',
      vendor: vendor.description || vendor.vertical?.name || '',
      vendorAr: vendor.descriptionAr || vendor.vertical?.nameAr || '',
      rating: vendor.rating ?? 0,
      ratingCount: vendor.ratingCount ?? 0,
      distanceKm,
      inCustomerZone,
      closestBranch,
      branches,
      deliveryTime,
      deliveryTimeEn,
      deliveryFeeAmount: deliveryFeeFields.deliveryFeeAmount,
      deliveryFee: deliveryFeeFields.deliveryFee,
      deliveryFeeEn: deliveryFeeFields.deliveryFeeEn,
      image:
        vendor.coverImage ||
        vendor.logo ||
        'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?q=80&w=600&auto=format&fit=crop',
      type: vendor.vertical?.slug || 'restaurant',
      tag: status === 'OPEN' ? 'Open' : 'Closed',
      menu:
        vendor.products?.map((p) => {
          const slug = vendor.vertical?.slug?.toLowerCase() || '';
          const name = vendor.vertical?.name?.toLowerCase() || '';
          const nameAr = vendor.vertical?.nameAr || '';
          const vendorSlug = vendor.slug?.toLowerCase() || '';
          const storeName = vendor.storeName?.toLowerCase() || '';
          const isPharmacy =
            slug.includes('pharmacy') ||
            slug.includes('pharmacies') ||
            slug.includes('pharmacies-') ||
            slug.includes('صيدلي') ||
            slug.includes('صيدليات') ||
            slug.includes('medical') ||
            slug.includes('medicine') ||
            slug.includes('pharma') ||
            name.includes('pharmacy') ||
            name.includes('pharmacies') ||
            name.includes('medical') ||
            name.includes('medicine') ||
            name.includes('pharma') ||
            nameAr.includes('صيدلي') ||
            nameAr.includes('صيدليات') ||
            vendorSlug.includes('pharmacy') ||
            vendorSlug.includes('صيدلي') ||
            vendorSlug.includes('صيدليات') ||
            storeName.includes('pharmacy') ||
            storeName.includes('صيدلي') ||
            storeName.includes('صيدليات') ||
            false;
          const pOffers = (p as any).offers as
            | Array<{
                id: string;
                variantId?: string | null;
                offerPrice: number;
                originalPrice?: number | null;
                startDate?: Date | null;
                endDate?: Date | null;
              }>
            | undefined;

          const now = new Date();
          const activeOffers = (pOffers || []).filter((o) => {
            if (o.startDate && new Date(o.startDate) > now) return false;
            if (o.endDate && new Date(o.endDate) < now) return false;
            return true;
          });

          // Product-wide active offer (where variantId is null or undefined)
          const productActiveOffer = activeOffers.find((o) => !o.variantId);

          // Variant-specific active offers mapped by variantId
          const variantOffersMap = new Map<string, (typeof activeOffers)[0]>();
          for (const o of activeOffers) {
            if (o.variantId) {
              variantOffersMap.set(o.variantId, o);
            }
          }

          const basePrice = p.basePrice ? Number(p.basePrice) : 0;
          const rawComparePrice = p.comparePrice
            ? Number(p.comparePrice)
            : null;

          let effectivePrice = basePrice;
          let effectiveComparePrice = rawComparePrice;

          // Discount ratio from product-wide active offer (if present)
          const productDiscountRatio =
            productActiveOffer &&
            productActiveOffer.originalPrice &&
            productActiveOffer.originalPrice > productActiveOffer.offerPrice
              ? (Number(productActiveOffer.originalPrice) -
                  Number(productActiveOffer.offerPrice)) /
                Number(productActiveOffer.originalPrice)
              : 0;

          if (productActiveOffer) {
            effectivePrice = Number(productActiveOffer.offerPrice);
            effectiveComparePrice = productActiveOffer.originalPrice
              ? Number(productActiveOffer.originalPrice)
              : rawComparePrice && rawComparePrice > effectivePrice
                ? rawComparePrice
                : basePrice;
          }

          const sortOptionGroupsByPrice = (groups: any[] = []) =>
            groups.map((g: any) => ({
              ...g,
              options: [...(g.options || [])].sort((a: any, b: any) => {
                const diff =
                  Number(a?.priceAdded ?? 0) - Number(b?.priceAdded ?? 0);
                if (diff !== 0) return diff;
                return String(a?.name ?? '').localeCompare(
                  String(b?.name ?? ''),
                );
              }),
            }));

          const computeMinRequiredOptionsCost = (groups: any[] = []): number => {
            let total = 0;
            for (const g of groups) {
              const rawMin = Number(g?.minSelect ?? 0);
              const effectiveMin = g?.isRequired
                ? Math.max(rawMin, 1)
                : rawMin;
              if (effectiveMin <= 0) continue;
              const opts = [...(g?.options || [])].sort(
                (a: any, b: any) =>
                  Number(a?.priceAdded ?? 0) - Number(b?.priceAdded ?? 0),
              );
              const take = Math.min(effectiveMin, opts.length);
              for (let i = 0; i < take; i++) {
                total += Number(opts[i]?.priceAdded ?? 0);
              }
            }
            return total;
          };

          const sortedProductOptionGroups = sortOptionGroupsByPrice(
            p.optionGroups || [],
          );

          // Map variants with discount calculations & price-sorted option groups
          const mappedVariants = (p.variants || [])
            .map((v: any) => {
              const vBasePrice = Number(v.basePrice || 0);
              const vRawCompare = v.comparePrice
                ? Number(v.comparePrice)
                : null;
              const originalRef =
                vRawCompare && vRawCompare > vBasePrice
                  ? vRawCompare
                  : vBasePrice;

              let vEffectivePrice = vBasePrice;
              let vEffectiveCompare = vRawCompare;

              // 1. Check for a dedicated variant-specific active offer first!
              const variantOffer = variantOffersMap.get(v.id);
              if (variantOffer) {
                vEffectivePrice = Number(variantOffer.offerPrice);
                vEffectiveCompare = variantOffer.originalPrice
                  ? Number(variantOffer.originalPrice)
                  : originalRef;
              } else if (productDiscountRatio > 0) {
                // 2. Apply product-wide proportional discount against the variant's
                // selling basePrice so an inflated comparePrice cannot raise the price.
                vEffectivePrice = Math.max(
                  0,
                  Math.round(vBasePrice * (1 - productDiscountRatio)),
                );
                vEffectiveCompare = originalRef;
              }

              return {
                ...v,
                price: vEffectivePrice,
                basePrice: vBasePrice,
                comparePrice:
                  vEffectiveCompare && vEffectiveCompare > vEffectivePrice
                    ? vEffectiveCompare
                    : null,
                optionGroups: sortOptionGroupsByPrice(v.optionGroups || []),
              };
            })
            .sort((a: any, b: any) => {
              const aStart =
                a.price + computeMinRequiredOptionsCost(a.optionGroups);
              const bStart =
                b.price + computeMinRequiredOptionsCost(b.optionGroups);
              if (aStart !== bStart) return aStart - bStart;
              if (a.price !== b.price) return a.price - b.price;
              return String(a.name ?? '').localeCompare(String(b.name ?? ''));
            });

          // If product has variants, starting price reflects the lowest in-stock variant price
          // (falling back to the lowest overall variant when all variants are out of stock).
          if ((p.hasVariants || mappedVariants.length > 0) && mappedVariants.length > 0) {
            const inStockVariants = mappedVariants.filter((mv: any) => {
              const tracks = mv.tracksStock == null ? true : mv.tracksStock === true;
              const stock = mv.stock == null ? null : Number(mv.stock);
              return !(tracks && stock !== null && stock <= 0);
            });
            const candidates =
              inStockVariants.length > 0 ? inStockVariants : mappedVariants;
            const minVariant = candidates[0];
            effectivePrice = minVariant.price;
            effectiveComparePrice = minVariant.comparePrice;
          }

          return {
            id: p.id,
            name: p.name,
            nameAr: p.nameAr || '',
            description: p.description,
            descriptionAr: p.descriptionAr || '',
            price: effectivePrice,
            basePrice: basePrice,
            stock: p.stock,
            tracksStock: p.tracksStock,
            comparePrice:
              effectiveComparePrice && effectiveComparePrice > effectivePrice
                ? effectiveComparePrice
                : null,
            image: p.imageUrl || '',
            category: p.categoryId, // Link to category
            sellByStrip: isPharmacy ? p.sellByStrip : false,
            stripsPerPackage: p.stripsPerPackage,
            hasVariants: p.hasVariants,
            variants: mappedVariants,
            optionGroups: sortedProductOptionGroups,
            branchAvailabilityMode: p.branchAvailabilityMode,
            branchAvailability: p.branchAvailability,
          };
        }) || [],
    };
  }

  private filterVendorMenuForBranch(
    vendor: Record<string, unknown>,
    branchId: string,
  ) {
    const categories = (vendor.categories as Array<any>) ?? [];
    const products = (vendor.products as Array<any>) ?? [];

    const availableCategories = categories.filter((c) => {
      if (c.branchAvailabilityMode === 'SPECIFIC') {
        const branchIds = (c.branchAvailability ?? []).map(
          (b: any) => b.branchId,
        );
        return branchIds.includes(branchId);
      }
      return true;
    });
    const availableCategoryIds = new Set(availableCategories.map((c) => c.id));

    const availableProducts = products.filter((p) => {
      if (p.categoryId && !availableCategoryIds.has(p.categoryId)) {
        return false;
      }
      if (p.branchAvailabilityMode === 'SPECIFIC') {
        const branchIds = (p.branchAvailability ?? []).map(
          (b: any) => b.branchId,
        );
        return branchIds.includes(branchId);
      }
      return true;
    });

    const productCategoryIds = new Set(
      availableProducts.map((p) => p.categoryId).filter(Boolean),
    );
    const finalCategories = availableCategories.filter((c) =>
      productCategoryIds.has(c.id),
    );

    const availableProductIds = new Set(
      availableProducts.map((p: any) => p.id),
    );
    const filteredMenu = Array.isArray(vendor.menu)
      ? vendor.menu.filter((m: any) => availableProductIds.has(m.id))
      : vendor.menu;

    return {
      ...vendor,
      categories: finalCategories,
      products: availableProducts,
      menu: filteredMenu,
    };
  }

  private async canViewVendorInternalFields(
    actor?: JwtAccessPayload,
    vendorId?: string | null,
  ): Promise<boolean> {
    if (!actor?.sub) return false;
    if (actor.role === Role.SUPER_ADMIN) return true;
    if (actor.role === Role.ADMIN) {
      const perms = actor.permissions ?? [];
      return (
        perms.includes(Permission.MANAGE_VENDORS) ||
        perms.includes(Permission.MANAGE_FINANCE) ||
        perms.includes(Permission.VIEW_STATISTICS) ||
        perms.includes(Permission.MANAGE_ORDERS) ||
        perms.includes(Permission.MANAGE_PRODUCTS)
      );
    }
    if (
      actor.role === Role.VENDOR_MEMBER &&
      vendorId &&
      typeof this.prisma.vendorMember?.findFirst === 'function'
    ) {
      const membership = await this.prisma.vendorMember.findFirst({
        where: { vendorId, userId: actor.sub },
        select: { id: true },
      });
      return Boolean(membership);
    }
    return false;
  }

  private sanitizeBranchForPublic<T extends Record<string, any>>(
    branch: T | null | undefined,
  ): T | null | undefined {
    if (!branch || typeof branch !== 'object') return branch;
    const {
      commissionRate: _commissionRate,
      isContracted: _isContracted,
      ...safeBranch
    } = branch;
    void _commissionRate;
    void _isContracted;
    return safeBranch as T;
  }

  private sanitizeVendorForPublic<T extends Record<string, any>>(vendor: T): T {
    if (!vendor || typeof vendor !== 'object') return vendor;
    const {
      walletBalance: _walletBalance,
      commissionRate: _commissionRate,
      isContracted: _isContracted,
      taxId: _taxId,
      _count,
      branches,
      closestBranch,
      ...rest
    } = vendor;
    void _walletBalance;
    void _commissionRate;
    void _isContracted;
    void _taxId;
    void _count;

    return {
      ...rest,
      ...(Array.isArray(branches)
        ? {
            branches: branches.map((b: Record<string, any>) =>
              this.sanitizeBranchForPublic(b),
            ),
          }
        : {}),
      ...(closestBranch !== undefined
        ? { closestBranch: this.sanitizeBranchForPublic(closestBranch) }
        : {}),
    } as T;
  }
}
