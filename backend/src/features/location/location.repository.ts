import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { haversineKm } from '../../common/geo/geo.utils';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';

export const DRIVER_GEO_POOL_KEY = 'otlobegy:driver-locations';
const DRIVER_FRESHNESS_KEY_PREFIX = 'otlobegy:driver-location-ts:';
const USER_DRIVER_MAP_KEY_PREFIX = 'otlobegy:user-driver-map:';
const DRIVER_ACTIVE_ORDER_KEY_PREFIX = 'otlobegy:driver-active-order:';

export interface ZoneLocationSummary {
  id: string;
  name: string;
  nameAr: string | null;
  isActive: boolean;
  baseDeliveryFeeOverride: number | null;
  minOrderAmountOverride: number | null;
}

export interface NearbyDriverCandidateRow {
  id: string;
  userId: string;
  tier: string | null;
  vehicleType: string | null;
  activeShiftId: string | null;
  isOnDelivery: boolean;
}

export interface OrderDriverLocationSnapshot {
  driverId: string | null;
  customerUserId: string;
  lastLng: number | null;
  lastLat: number | null;
}

/**
 * Pure persistence & PostGIS/Redis-Geo query repository for the location feature.
 * Contains no business policies (settings thresholds, privacy rules, ownership,
 * or presence heuristics); domain services supply those parameters explicitly.
 */
@Injectable()
export class LocationRepository {
  constructor(
    private readonly prisma: PrismaService,
    private readonly redis: RedisService,
  ) {}

  // ─── Redis Geo & Presence Cache Primitives ───────────────────────────────

  async getCachedUserDriverId(userId: string): Promise<string | null> {
    return this.redis.get(`${USER_DRIVER_MAP_KEY_PREFIX}${userId}`);
  }

  async cacheUserDriverId(
    userId: string,
    driverId: string,
    ttlSecs: number,
  ): Promise<void> {
    await this.redis.set(
      `${USER_DRIVER_MAP_KEY_PREFIX}${userId}`,
      driverId,
      ttlSecs,
    );
  }

  async clearCachedUserDriverId(userId: string): Promise<void> {
    await this.redis.del(`${USER_DRIVER_MAP_KEY_PREFIX}${userId}`);
  }

  async getCachedDriverActiveOrderRaw(
    driverId: string,
  ): Promise<string | null> {
    return this.redis.get(`${DRIVER_ACTIVE_ORDER_KEY_PREFIX}${driverId}`);
  }

  async setCachedDriverActiveOrderRaw(
    driverId: string,
    payloadJson: string,
    ttlSecs: number,
  ): Promise<void> {
    await this.redis.set(
      `${DRIVER_ACTIVE_ORDER_KEY_PREFIX}${driverId}`,
      payloadJson,
      ttlSecs,
    );
  }

  async clearCachedDriverActiveOrder(driverId: string): Promise<void> {
    await this.redis.del(`${DRIVER_ACTIVE_ORDER_KEY_PREFIX}${driverId}`);
  }

  async upsertDriverGeoPoint(
    driverId: string,
    lng: number,
    lat: number,
    freshnessTtlSecs: number,
  ): Promise<void> {
    await Promise.all([
      this.redis.geoadd(DRIVER_GEO_POOL_KEY, lng, lat, driverId),
      this.redis.set(
        `${DRIVER_FRESHNESS_KEY_PREFIX}${driverId}`,
        String(Date.now()),
        freshnessTtlSecs,
      ),
    ]);
  }

  async isDriverLocationFresh(driverId: string): Promise<boolean> {
    const ts = await this.redis.get(
      `${DRIVER_FRESHNESS_KEY_PREFIX}${driverId}`,
    );
    return ts !== null;
  }

  /**
   * Batch-check Redis GPS freshness keys in a single MGET round-trip.
   * Returns the subset of `driverIds` whose freshness key is still alive.
   */
  async filterFreshDriverIds(driverIds: string[]): Promise<Set<string>> {
    if (driverIds.length === 0) return new Set();
    if (typeof this.redis.mget !== 'function') {
      return new Set(driverIds);
    }
    const CHUNK = 500;
    const fresh = new Set<string>();
    for (let offset = 0; offset < driverIds.length; offset += CHUNK) {
      const slice = driverIds.slice(offset, offset + CHUNK);
      const keys = slice.map((id) => `${DRIVER_FRESHNESS_KEY_PREFIX}${id}`);
      const values = await this.redis.mget(keys);
      for (let i = 0; i < slice.length; i++) {
        if (values[i] !== null && values[i] !== undefined) {
          fresh.add(slice[i]);
        }
      }
    }
    return fresh;
  }

  async getDriverLocation(
    driverId: string,
  ): Promise<{ lng: number; lat: number } | null> {
    return this.redis.geopos(DRIVER_GEO_POOL_KEY, driverId);
  }

  async removeDriverLocation(driverId: string): Promise<void> {
    await this.flushDriverLocationsToPostgres([driverId]);
    await Promise.all([
      this.redis.zrem(DRIVER_GEO_POOL_KEY, driverId),
      typeof this.redis.del === 'function'
        ? this.redis.del(`${DRIVER_FRESHNESS_KEY_PREFIX}${driverId}`)
        : Promise.resolve(),
    ]);
  }

  async removeDriverLocations(driverIds: string[]): Promise<number> {
    if (driverIds.length === 0) return 0;
    await this.flushDriverLocationsToPostgres(driverIds);
    const [removed] = await Promise.all([
      this.redis.zremMembers(DRIVER_GEO_POOL_KEY, driverIds),
      typeof this.redis.del === 'function'
        ? this.redis.del(
            ...driverIds.map((id) => `${DRIVER_FRESHNESS_KEY_PREFIX}${id}`),
          )
        : Promise.resolve(),
    ]);
    return removed;
  }

  async persistDriverLastLocation(
    driverId: string,
    lng: number,
    lat: number,
  ): Promise<void> {
    if (
      !driverId ||
      !Number.isFinite(lng) ||
      !Number.isFinite(lat) ||
      typeof this.prisma?.$executeRaw !== 'function'
    ) {
      return;
    }
    await this.prisma.$executeRaw`
      UPDATE drivers
      SET
        "lastLocation" = ST_SetSRID(ST_MakePoint(${lng}, ${lat}), 4326),
        "lastLocationUpdate" = NOW()
      WHERE id = ${driverId}
    `;
  }

  /**
   * Flushes drivers' final live Redis coordinates into Postgres `drivers.lastLocation`
   * before evicting them from the active Redis GEO pool so customer tracking never
   * rolls back to an older shift-start coordinate when a driver turns off GPS.
   */
  private async flushDriverLocationsToPostgres(
    driverIds: string[],
  ): Promise<void> {
    if (
      driverIds.length === 0 ||
      typeof this.prisma?.$executeRaw !== 'function'
    ) {
      return;
    }
    try {
      const positions = new Map<string, { lng: number; lat: number }>();
      if (typeof this.redis?.geoposMany === 'function') {
        const fetched = await this.redis.geoposMany(
          DRIVER_GEO_POOL_KEY,
          driverIds,
        );
        for (const [id, pos] of fetched.entries()) {
          positions.set(id, pos);
        }
      } else if (
        driverIds.length === 1 &&
        typeof this.redis?.geopos === 'function'
      ) {
        const pos = await this.redis.geopos(DRIVER_GEO_POOL_KEY, driverIds[0]);
        if (pos) positions.set(driverIds[0], pos);
      }

      if (positions.size === 0) return;

      await Promise.all(
        Array.from(positions.entries()).map(([driverId, pos]) =>
          this.persistDriverLastLocation(driverId, pos.lng, pos.lat).catch(
            () => undefined,
          ),
        ),
      );
    } catch {
      // Best-effort snapshot: never block stale-driver eviction.
    }
  }

  async georadiusDrivers(
    longitude: number,
    latitude: number,
    radiusKm: number,
    limit: number,
  ): Promise<Array<{ member: string; distanceKm: number }>> {
    return this.redis.georadius(
      DRIVER_GEO_POOL_KEY,
      longitude,
      latitude,
      radiusKm,
      limit,
    );
  }

  async scanDriverGeoMembers(pageSize = 1000): Promise<string[]> {
    const seen = new Set<string>();
    for (let offset = 0; ; offset += pageSize) {
      const chunk = await this.redis.zrange(
        DRIVER_GEO_POOL_KEY,
        offset,
        offset + pageSize - 1,
      );
      if (chunk.length === 0) break;
      for (const member of chunk) {
        seen.add(member);
      }
      if (chunk.length < pageSize) break;
    }
    return Array.from(seen);
  }

  async getLiveDriverLocations(
    driverIds: string[],
  ): Promise<Map<string, { lng: number; lat: number; isFresh: boolean }>> {
    const map = new Map<
      string,
      { lng: number; lat: number; isFresh: boolean }
    >();
    if (driverIds.length === 0) return map;

    const positions = await this.redis.geoposMany(
      DRIVER_GEO_POOL_KEY,
      driverIds,
    );
    const presentIds = [...positions.keys()];
    if (presentIds.length === 0) return map;

    const freshIds = await this.filterFreshDriverIds(presentIds);
    for (const id of presentIds) {
      map.set(id, { ...positions.get(id)!, isFresh: freshIds.has(id) });
    }
    return map;
  }

  // ─── Prisma / PostGIS Data Queries ────────────────────────────────────────

  async findDriverByUserId(userId: string): Promise<{
    id: string;
    status: string;
    isApproved?: boolean;
    deletedAt?: Date | null;
  } | null> {
    return this.prisma.driver.findUnique({
      where: { userId },
      select: { id: true, status: true, isApproved: true, deletedAt: true },
    });
  }

  async findEligibleGeoPoolDriverIds(
    driverIds: string[],
    allowedStatuses: readonly string[],
    options?: { requireApproved?: boolean; chunkSize?: number },
  ): Promise<Set<string>> {
    const valid = new Set<string>();
    if (driverIds.length === 0 || allowedStatuses.length === 0) return valid;

    const chunkSize = options?.chunkSize ?? 500;
    const approvedClause = options?.requireApproved
      ? Prisma.sql`AND d."isApproved" = true`
      : Prisma.empty;

    for (let i = 0; i < driverIds.length; i += chunkSize) {
      const chunk = driverIds.slice(i, i + chunkSize);
      const rows = await this.prisma.$queryRaw<Array<{ id: string }>>`
        SELECT d.id
        FROM drivers d
        WHERE d.id IN (${Prisma.join(chunk)})
          AND d."deletedAt" IS NULL
          ${approvedClause}
          AND d."hasUnpaidCommission" = false
          AND d.status IN (${Prisma.join(
            allowedStatuses.map((s) => Prisma.sql`${s}::"DriverStatus"`),
          )})
      `;
      for (const r of rows) {
        valid.add(r.id);
      }
    }

    return valid;
  }

  async getPersistedDriverLocations(
    driverIds: string[],
  ): Promise<Map<string, { lng: number; lat: number }>> {
    const map = new Map<string, { lng: number; lat: number }>();
    if (driverIds.length === 0) return map;

    const rows = await this.prisma.$queryRaw<
      Array<{ id: string; lng: number | null; lat: number | null }>
    >`
      SELECT
        id,
        ST_X("lastLocation"::geometry) AS "lng",
        ST_Y("lastLocation"::geometry) AS "lat"
      FROM drivers
      WHERE id IN (${Prisma.join(driverIds)})
    `;

    for (const r of rows) {
      if (r.lng != null && r.lat != null) {
        map.set(r.id, { lng: Number(r.lng), lat: Number(r.lat) });
      }
    }
    return map;
  }

  async queryOrderDriverLocationSnapshot(
    orderId: string,
  ): Promise<OrderDriverLocationSnapshot | null> {
    const rows = await this.prisma.$queryRaw<OrderDriverLocationSnapshot[]>`
      SELECT
        ag."primaryDriverId" AS "driverId",
        c."userId" AS "customerUserId",
        ST_X(d."lastLocation"::geometry) AS "lastLng",
        ST_Y(d."lastLocation"::geometry) AS "lastLat"
      FROM orders o
      JOIN customers c ON c.id = o."customerId"
      LEFT JOIN LATERAL (
        SELECT g."primaryDriverId"
        FROM order_delivery_groups g
        WHERE g."orderId" = o.id
          AND g."primaryDriverId" IS NOT NULL
          AND g.status NOT IN (
            'CANCELLED'::"DeliveryGroupStatus",
            'DELIVERED'::"DeliveryGroupStatus"
          )
        ORDER BY g.sequence ASC
        LIMIT 1
      ) ag ON TRUE
      LEFT JOIN drivers d ON d.id = ag."primaryDriverId"
      WHERE o.id = ${orderId}
      LIMIT 1
    `;
    return rows[0] ?? null;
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
      return 0;
    }
    return haversineKm(
      { lng: fromLng, lat: fromLat },
      { lng: toLng, lat: toLat },
    );
  }

  async queryNearbyEligibleDrivers(params: {
    candidateIds: string[];
    longitude: number;
    latitude: number;
    allowedVehicleTypes: string[];
    requireActiveShift: boolean;
    shiftRequiredVehicleTypes?: readonly string[];
    maxActiveOrders: number;
    maxVendorMeters: number;
    maxCustomerMeters: number;
    activeOrderStatuses: readonly string[];
    dropoffLocation?: { lng: number; lat: number } | null;
    allowStacking?: boolean;
  }): Promise<NearbyDriverCandidateRow[]> {
    const {
      candidateIds,
      longitude,
      latitude,
      allowedVehicleTypes,
      requireActiveShift,
      shiftRequiredVehicleTypes,
      maxActiveOrders,
      maxVendorMeters,
      maxCustomerMeters,
      activeOrderStatuses,
      dropoffLocation,
      allowStacking = true,
    } = params;

    if (candidateIds.length === 0 || allowedVehicleTypes.length === 0) {
      return [];
    }

    const vehicleTypeCond = Prisma.sql`AND d."vehicleType" IS NOT NULL AND d."vehicleType" IN (${Prisma.join(
      allowedVehicleTypes.map((v) => Prisma.sql`${v}::"VehicleType"`),
    )})`;

    const activeShiftCond = !requireActiveShift
      ? Prisma.empty
      : shiftRequiredVehicleTypes && shiftRequiredVehicleTypes.length > 0
        ? Prisma.sql`AND (ds.id IS NOT NULL OR d."vehicleType" NOT IN (${Prisma.join(
            shiftRequiredVehicleTypes.map((v) => Prisma.sql`${v}::"VehicleType"`),
          )}))`
        : Prisma.sql`AND ds.id IS NOT NULL`;

    const activeStatusCond =
      activeOrderStatuses.length > 0
        ? Prisma.sql`AND g.status IN (${Prisma.join(
            activeOrderStatuses.map(
              (s) => Prisma.sql`${s}::"DeliveryGroupStatus"`,
            ),
          )})`
        : Prisma.sql`AND FALSE`;
    const corridorCond = dropoffLocation
      ? Prisma.sql`AND EXISTS (
          SELECT 1
          FROM order_delivery_groups g
          JOIN orders o ON o.id = g."orderId"
          LEFT JOIN order_delivery_group_items gi ON gi."deliveryGroupId" = g.id
          LEFT JOIN order_vendor_fulfillments f
            ON f.id = gi."fulfillmentId"
            AND f.status NOT IN ('REJECTED'::"OrderVendorFulfillmentStatus", 'CANCELLED'::"OrderVendorFulfillmentStatus")
          LEFT JOIN vendor_branches b ON b.id = f."vendorBranchId"
          WHERE (g."primaryDriverId" = d.id OR g."assistDriverId" = d.id)
            ${activeStatusCond}
            AND o.type <> 'RIDE'::"OrderType"
            AND ST_DWithin(
              COALESCE(b."location", o."pickupLocation")::geography,
              ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)::geography,
              ${maxVendorMeters}
            )
            AND ST_DWithin(
              o."deliveryLocation"::geography,
              ST_SetSRID(ST_MakePoint(${dropoffLocation.lng}, ${dropoffLocation.lat}), 4326)::geography,
              ${maxCustomerMeters}
            )
        )`
      : Prisma.empty;

    const driverAvailabilityCond =
      maxActiveOrders > 1 && allowStacking
        ? Prisma.sql`AND (
            d.status = 'ONLINE'::"DriverStatus"
            OR (
              d.status = 'ON_DELIVERY'::"DriverStatus"
              AND EXISTS (
                SELECT 1
                FROM order_delivery_groups g
                JOIN orders o ON o.id = g."orderId"
                WHERE (g."primaryDriverId" = d.id OR g."assistDriverId" = d.id)
                  ${activeStatusCond}
                HAVING COUNT(*)::int < ${maxActiveOrders}
                  AND COUNT(*) FILTER (WHERE o.type = 'RIDE'::"OrderType") = 0
              )
              ${corridorCond}
            )
          )`
        : Prisma.sql`AND d.status = 'ONLINE'::"DriverStatus"`;

    return this.prisma.$queryRaw<NearbyDriverCandidateRow[]>`
      SELECT
        d.id,
        d."userId",
        d.tier,
        d."vehicleType"::text AS "vehicleType",
        ds.id AS "activeShiftId",
        (d.status = 'ON_DELIVERY'::"DriverStatus") AS "isOnDelivery"
      FROM drivers d
      LEFT JOIN LATERAL (
        SELECT id
        FROM driver_shifts
        WHERE "driverId" = d.id
          AND status = 'ACTIVE'::"DriverShiftStatus"
        ORDER BY "actualStart" DESC NULLS LAST, "createdAt" DESC
        LIMIT 1
      ) ds ON TRUE
      WHERE d.id IN (${Prisma.join(candidateIds)})
        ${driverAvailabilityCond}
        AND d."deletedAt" IS NULL
        AND d."isApproved" = true
        AND d."hasUnpaidCommission" = false
        ${vehicleTypeCond}
        ${activeShiftCond}
    `;
  }

  /**
   * Verifies inside an active Prisma transaction (or client) whether a driver
   * who is already carrying active non-RIDE delivery group(s) has at least one
   * active order whose pickup & dropoff lie within the configured batching
   * corridor of the candidate order. Prevents concurrent acceptance of two
   * simultaneous offers on opposite sides of the city from bypassing
   * `batchMaxVendorDistanceKm` / `batchMaxCustomerDistanceKm`.
   */
  async isDriverWithinBatchCorridor(
    client: Pick<PrismaService, '$queryRaw'>,
    params: {
      driverId: string;
      pickupLocation: { lng: number; lat: number };
      dropoffLocation: { lng: number; lat: number };
      maxVendorMeters: number;
      maxCustomerMeters: number;
      activeOrderStatuses: readonly string[];
    },
  ): Promise<boolean> {
    const {
      driverId,
      pickupLocation,
      dropoffLocation,
      maxVendorMeters,
      maxCustomerMeters,
      activeOrderStatuses,
    } = params;
    if (
      activeOrderStatuses.length === 0 ||
      !Number.isFinite(pickupLocation.lng) ||
      !Number.isFinite(pickupLocation.lat) ||
      !Number.isFinite(dropoffLocation.lng) ||
      !Number.isFinite(dropoffLocation.lat)
    ) {
      return false;
    }

    const rows = await client.$queryRaw<Array<{ matched: boolean }>>`
      SELECT EXISTS (
        SELECT 1
        FROM order_delivery_groups g
        JOIN orders o ON o.id = g."orderId"
        LEFT JOIN order_delivery_group_items gi ON gi."deliveryGroupId" = g.id
        LEFT JOIN order_vendor_fulfillments f
          ON f.id = gi."fulfillmentId"
          AND f.status NOT IN ('REJECTED'::"OrderVendorFulfillmentStatus", 'CANCELLED'::"OrderVendorFulfillmentStatus")
        LEFT JOIN vendor_branches b ON b.id = f."vendorBranchId"
        WHERE (g."primaryDriverId" = ${driverId} OR g."assistDriverId" = ${driverId})
          AND g.status IN (${Prisma.join(
            activeOrderStatuses.map(
              (s) => Prisma.sql`${s}::"DeliveryGroupStatus"`,
            ),
          )})
          AND o.type <> 'RIDE'::"OrderType"
          AND ST_DWithin(
            COALESCE(b."location", o."pickupLocation")::geography,
            ST_SetSRID(ST_MakePoint(${pickupLocation.lng}, ${pickupLocation.lat}), 4326)::geography,
            ${maxVendorMeters}
          )
          AND ST_DWithin(
            o."deliveryLocation"::geography,
            ST_SetSRID(ST_MakePoint(${dropoffLocation.lng}, ${dropoffLocation.lat}), 4326)::geography,
            ${maxCustomerMeters}
          )
      ) AS matched
    `;
    return rows[0]?.matched === true;
  }

  // ─── PostGIS Zone Spatial Queries ─────────────────────────────────────────

  async isPointInZone(
    zoneId: string,
    longitude: number,
    latitude: number,
    options?: { activeOnly?: boolean },
  ): Promise<boolean> {
    const activeClause = options?.activeOnly
      ? Prisma.sql`AND "isActive" = true`
      : Prisma.empty;
    const rows = await this.prisma.$queryRaw<{ inside: boolean }[]>`
      SELECT ST_Covers(
        ST_MakeValid("boundary"),
        ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)
      ) AS inside
      FROM zones
      WHERE id = ${zoneId}
        ${activeClause}
      LIMIT 1
    `;
    return rows[0]?.inside === true;
  }

  async findContainingActiveZone(
    longitude: number,
    latitude: number,
  ): Promise<ZoneLocationSummary | null> {
    const zones = await this.prisma.$queryRaw<ZoneLocationSummary[]>`
      SELECT
        "id", "name", "nameAr", "isActive",
        "baseDeliveryFeeOverride", "minOrderAmountOverride"
      FROM "zones"
      WHERE "boundary" && ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)
        AND ST_Covers(
          ST_MakeValid("boundary"),
          ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)
        )
        AND "isActive" = true
      ORDER BY ST_Area("boundary") ASC
      LIMIT 1
    `;
    return zones[0] ?? null;
  }

  async findClosestActiveZoneId(
    longitude: number,
    latitude: number,
  ): Promise<string | null> {
    const rows = await this.prisma.$queryRaw<Array<{ id: string }>>`
      SELECT "id"
      FROM "zones"
      WHERE "isActive" = true
      ORDER BY ST_Distance(
        "boundary"::geography,
        ST_SetSRID(ST_MakePoint(${longitude}, ${latitude}), 4326)::geography
      ) ASC
      LIMIT 1
    `;
    return rows[0]?.id ?? null;
  }

  // ─── Dispatch / Order Location Context Queries ────────────────────────────

  async getOrderLocationContext(orderId: string): Promise<{
    requestedVehicleType: string | null;
    lng: number;
    lat: number;
    deliveryLng: number;
    deliveryLat: number;
  } | null> {
    const rows = await this.prisma.$queryRaw<any[]>`
      SELECT
        o."requestedVehicleType",
        COALESCE(
          ST_X(o."pickupLocation"::geometry),
          fb.lng,
          ST_X(o."deliveryLocation"::geometry)
        ) AS lng,
        COALESCE(
          ST_Y(o."pickupLocation"::geometry),
          fb.lat,
          ST_Y(o."deliveryLocation"::geometry)
        ) AS lat,
        ST_X(o."deliveryLocation"::geometry) AS "deliveryLng",
        ST_Y(o."deliveryLocation"::geometry) AS "deliveryLat"
      FROM orders o
      LEFT JOIN LATERAL (
        SELECT
          ST_X(b.location::geometry) AS lng,
          ST_Y(b.location::geometry) AS lat
        FROM order_vendor_fulfillments f
        JOIN vendor_branches b ON b.id = f."vendorBranchId"
        WHERE f."orderId" = o.id
          AND f.status NOT IN ('REJECTED'::"OrderVendorFulfillmentStatus", 'CANCELLED'::"OrderVendorFulfillmentStatus")
        ORDER BY f."createdAt" ASC
        LIMIT 1
      ) fb ON TRUE
      WHERE o.id = ${orderId}
    `;
    return rows[0] || null;
  }

  async getDeliveryGroupPickupLocation(
    deliveryGroupId: string,
  ): Promise<{ lng: number; lat: number } | null> {
    const rows = await this.prisma.$queryRaw<any[]>`
      SELECT ST_X(b."location"::geometry) AS lng,
             ST_Y(b."location"::geometry) AS lat
      FROM order_delivery_group_items gi
      JOIN order_vendor_fulfillments f ON f.id = gi."fulfillmentId"
      JOIN vendor_branches b ON b.id = f."vendorBranchId"
      WHERE gi."deliveryGroupId" = ${deliveryGroupId}
        AND f.status NOT IN ('REJECTED'::"OrderVendorFulfillmentStatus", 'CANCELLED'::"OrderVendorFulfillmentStatus")
      ORDER BY gi.sequence ASC
      LIMIT 1
    `;
    return rows[0] || null;
  }
}
