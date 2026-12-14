import { Injectable, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { haversineKm } from '../../../common/geo/geo.utils';
import { PrismaService } from '../../../infrastructure/prisma/prisma.service';
import { RoutingService } from '../../location/routing.service';

export interface NearestBranchLocationResult {
  id: string;
  zoneId: string | null;
  lng: number;
  lat: number;
  isContracted: boolean | null;
  commissionRate?: number | null;
  name?: string;
  nameAr?: string | null;
  address?: string | null;
  phone?: string | null;
}

export interface BranchWithProductCoverage extends NearestBranchLocationResult {
  coveredProductIds: string[];
}

/**
 * PostGIS spatial lookups required during order placement & quote calculation.
 */
@Injectable()
export class OrderGeoRepository {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly routingService?: RoutingService,
  ) {}

  private buildZoneFilter(zoneId?: string): Prisma.Sql {
    return zoneId
      ? Prisma.sql`
        AND EXISTS (
          SELECT 1
          FROM zones z
          WHERE z.id = ${zoneId}
            AND z."isActive" = true
            AND z.boundary && vendor_branches."location"
            AND ST_Covers(ST_MakeValid(z.boundary), vendor_branches."location")
        )`
      : Prisma.empty;
  }

  async getZoneAtLocation(lng: number, lat: number) {
    const rows = await this.prisma.$queryRaw<
      Array<{
        id: string;
        baseDeliveryFeeOverride: number | null;
        minOrderAmountOverride: number | null;
      }>
    >`
      SELECT id, "baseDeliveryFeeOverride", "minOrderAmountOverride"
      FROM zones
      WHERE boundary && ST_SetSRID(ST_MakePoint(${lng}, ${lat}), 4326)
        AND ST_Covers(
          ST_MakeValid(boundary),
          ST_SetSRID(ST_MakePoint(${lng}, ${lat}), 4326)
        )
        AND "isActive" = true
      ORDER BY ST_Area(boundary) ASC
      LIMIT 1
    `;
    return rows[0] ?? null;
  }

  async getNearestOpenBranchLocation(
    vendorId: string,
    toLng: number,
    toLat: number,
    zoneId?: string,
    productIds: string[] = [],
  ): Promise<NearestBranchLocationResult | null> {
    const zoneFilter = this.buildZoneFilter(zoneId);
    // Prefer the nearest branch that can actually fulfil every cart line.
    // ALL products pass; SPECIFIC products need a matching availability row.
    const availabilityFilter =
      productIds.length > 0
        ? Prisma.sql`
          AND NOT EXISTS (
            SELECT 1
            FROM products p
            LEFT JOIN menu_categories c ON c.id = p."categoryId"
            WHERE p.id IN (${Prisma.join(productIds)})
              AND (
                (
                  p."branchAvailabilityMode" = 'SPECIFIC'
                  AND NOT EXISTS (
                    SELECT 1
                    FROM product_branch_availability pba
                    WHERE pba."productId" = p.id
                      AND pba."branchId" = vendor_branches.id
                  )
                )
                OR
                (
                  c."branchAvailabilityMode" = 'SPECIFIC'
                  AND NOT EXISTS (
                    SELECT 1
                    FROM category_branch_availability cba
                    WHERE cba."categoryId" = c.id
                      AND cba."branchId" = vendor_branches.id
                  )
                )
              )
          )`
        : Prisma.empty;
    const rows = await this.prisma.$queryRaw<NearestBranchLocationResult[]>`
      SELECT
        id,
        name,
        "nameAr",
        address,
        phone,
        "zoneId",
        "isContracted",
        "commissionRate",
        ST_X(location::geometry) AS lng,
        ST_Y(location::geometry) AS lat
      FROM vendor_branches
      WHERE "vendorId"::text = ${vendorId}::text
        AND "isOpen" = true
        ${zoneFilter}
        ${availabilityFilter}
      ORDER BY
        ST_Distance(
          location::geography,
          ST_SetSRID(ST_MakePoint(${toLng}, ${toLat}), 4326)::geography
        ) ASC
      LIMIT 1
    `;
    return rows[0] ?? null;
  }

  /**
   * Returns all open branches for `vendorId` within `zoneId` ordered closest
   * first, annotated with the subset of `productIds` each branch can fulfil.
   */
  async getOpenBranchesWithProductAvailability(
    vendorId: string,
    toLng: number,
    toLat: number,
    zoneId?: string,
    productIds: string[] = [],
  ): Promise<BranchWithProductCoverage[]> {
    const zoneFilter = this.buildZoneFilter(zoneId);
    const branches = await this.prisma.$queryRaw<NearestBranchLocationResult[]>`
      SELECT
        id,
        name,
        "nameAr",
        address,
        phone,
        "zoneId",
        "isContracted",
        "commissionRate",
        ST_X(location::geometry) AS lng,
        ST_Y(location::geometry) AS lat
      FROM vendor_branches
      WHERE "vendorId"::text = ${vendorId}::text
        AND "isOpen" = true
        ${zoneFilter}
      ORDER BY
        ST_Distance(
          location::geography,
          ST_SetSRID(ST_MakePoint(${toLng}, ${toLat}), 4326)::geography
        ) ASC
    `;

    if (branches.length === 0 || productIds.length === 0) {
      return branches.map((b) => ({ ...b, coveredProductIds: [] }));
    }

    const branchIds = branches.map((b) => b.id);
    const products = await this.prisma.product.findMany({
      where: { id: { in: productIds } },
      select: {
        id: true,
        branchAvailabilityMode: true,
        branchAvailability: {
          where: { branchId: { in: branchIds } },
          select: { branchId: true },
        },
        category: {
          select: {
            branchAvailabilityMode: true,
            branchAvailability: {
              where: { branchId: { in: branchIds } },
              select: { branchId: true },
            },
          },
        },
      },
    });

    const productMeta = products.map((p) => ({
      id: p.id,
      specificProduct: p.branchAvailabilityMode === 'SPECIFIC',
      productBranches: new Set(p.branchAvailability.map((a) => a.branchId)),
      specificCategory: p.category?.branchAvailabilityMode === 'SPECIFIC',
      categoryBranches: new Set(
        (p.category?.branchAvailability ?? []).map((a) => a.branchId),
      ),
    }));

    return branches.map((b) => ({
      ...b,
      coveredProductIds: productMeta
        .filter(
          (pm) =>
            (!pm.specificProduct || pm.productBranches.has(b.id)) &&
            (!pm.specificCategory || pm.categoryBranches.has(b.id)),
        )
        .map((pm) => pm.id),
    }));
  }

  async getDistanceKm(
    fromLng: number,
    fromLat: number,
    toLng: number,
    toLat: number,
  ): Promise<number> {
    if (
      !Number.isFinite(fromLng) ||
      !Number.isFinite(fromLat) ||
      !Number.isFinite(toLng) ||
      !Number.isFinite(toLat)
    ) {
      return 3;
    }
    if (this.routingService) {
      try {
        const road = await this.routingService.computeRoadDistanceKm(
          { lng: fromLng, lat: fromLat },
          { lng: toLng, lat: toLat },
        );
        if (Number.isFinite(road.distanceKm) && road.distanceKm >= 0) {
          return road.distanceKm;
        }
      } catch {
        // Graceful fallback to straight-line below.
      }
    }
    return haversineKm(
      { lng: fromLng, lat: fromLat },
      { lng: toLng, lat: toLat },
    );
  }
}
