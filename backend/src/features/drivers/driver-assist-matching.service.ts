import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import {
  DeliveryGroupStatus,
  DriverAssistRequestStatus,
  DriverShiftStatus,
  DriverStatus,
  OrderType,
  Prisma,
  VehicleType,
} from '@prisma/client';
import { DriverErrors } from '../../common/constants/response.constants';
import { DriverAssistOfferedEvent } from '../../common/events';
import { EVENTS } from '../../common/events/event-names';
import { haversineKm } from '../../common/geo/geo.utils';
import { requiresActiveShiftForOrderType } from '../../common/orders/money.helper';
import type { JwtAccessPayload } from '../../common/interfaces/jwt-payload.interface';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { RedisService } from '../../infrastructure/redis/redis.service';
import { LocationRepository } from '../location/location.repository';
import {
  isDriverVehicleEligibleForOrder,
  resolveAllowedVehicleTypes,
} from '../location/driver-geo-search.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';

@Injectable()
export class DriverAssistMatchingService {
  private readonly logger = new Logger(DriverAssistMatchingService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly eventEmitter: EventEmitter2,
    private readonly platformSettings: PlatformSettingsService,
    private readonly locationRepository: LocationRepository,
    private readonly redis: RedisService,
  ) {}

  async findBestCandidate(request: {
    deliveryGroupId: string;
    orderId: string;
  }): Promise<string> {
    const nearest = await this.findNearestEligibleAssistDrivers(request, 1);
    if (nearest.length === 0) {
      throw new BadRequestException(DriverErrors.ASSIST_DRIVER_NOT_ELIGIBLE);
    }
    return nearest[0];
  }

  async offerAssistToNearest(
    requestId: string,
    actor: JwtAccessPayload,
    limit = 5,
  ) {
    const request = await this.prisma.driverAssistRequest.findUnique({
      where: { id: requestId },
      select: {
        id: true,
        status: true,
        orderId: true,
        deliveryGroupId: true,
        reason: true,
        order: { select: { orderNumber: true } },
        deliveryGroup: { select: { deliveryFee: true, assistFee: true } },
      },
    });
    if (!request) {
      throw new NotFoundException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    }
    if (
      request.status !== DriverAssistRequestStatus.APPROVED &&
      request.status !== DriverAssistRequestStatus.PENDING
    ) {
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_PENDING);
    }
    const driverIds = await this.findNearestEligibleAssistDrivers(
      request,
      limit,
    );
    if (driverIds.length === 0) {
      throw new BadRequestException(DriverErrors.ASSIST_DRIVER_NOT_ELIGIBLE);
    }

    if (request.status === DriverAssistRequestStatus.PENDING) {
      await this.prisma.driverAssistRequest.update({
        where: { id: requestId },
        data: {
          status: DriverAssistRequestStatus.APPROVED,
          reviewedByUserId: actor.sub,
          reviewedAt: new Date(),
        },
      });
    }

    const orderNumber = request.order?.orderNumber ?? '';
    const proposedAssistFee = Number(
      request.deliveryGroup?.assistFee ??
        request.deliveryGroup?.deliveryFee ??
        0,
    );

    const ttlSecs = 15;
    const expiresAt = new Date(Date.now() + ttlSecs * 1000);
    const offerKey = `assist:offer:${requestId}`;
    await this.redis.set(
      offerKey,
      JSON.stringify({
        driverIds,
        orderId: request.orderId,
        orderNumber,
        deliveryGroupId: request.deliveryGroupId ?? null,
        reason: request.reason ?? '',
        proposedAssistFee,
        expiresAt: expiresAt.toISOString(),
      }),
      ttlSecs,
    );

    if (typeof this.redis.sadd === 'function') {
      await Promise.all(
        driverIds.map(async (dId) => {
          const idxKey = `assist:driver-offers:${dId}`;
          await this.redis.sadd(idxKey, requestId);
          if (typeof this.redis.expire === 'function') {
            await this.redis.expire(idxKey, ttlSecs + 60);
          }
        }),
      );
    }

    const drivers = await this.prisma.driver.findMany({
      where: { id: { in: driverIds } },
      select: { userId: true },
    });
    const targetUserIds = drivers
      .map((d) => d.userId)
      .filter((id): id is string => Boolean(id));

    if (targetUserIds.length > 0) {
      this.eventEmitter.emit(
        EVENTS.DRIVER_ASSIST_OFFERED,
        new DriverAssistOfferedEvent(
          requestId,
          request.orderId,
          targetUserIds,
          expiresAt.toISOString(),
          orderNumber,
          request.reason ?? '',
          proposedAssistFee,
          request.deliveryGroupId ?? null,
        ),
      );
    }

    return { offered: driverIds, expiresAt: expiresAt.toISOString() };
  }

  /**
   * Driver responds to an assist offer. On decline, updates the Redis offer
   * set and returns `{ declined: true }`; on accept, returns `{ acceptedDriverId }`
   * for `DriverAssistService` to complete CAS assignment.
   */
  async respondToAssistOffer(
    actor: JwtAccessPayload,
    requestId: string,
    accept: boolean,
  ): Promise<{ declined: true } | { acceptedDriverId: string }> {
    const driver = await this.prisma.driver.findUnique({
      where: { userId: actor.sub },
      select: { id: true },
    });
    if (!driver) throw new NotFoundException(DriverErrors.PROFILE_NOT_FOUND);

    const request = await this.prisma.driverAssistRequest.findUnique({
      where: { id: requestId },
      select: { id: true, status: true },
    });
    if (!request) {
      throw new NotFoundException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    }
    if (request.status !== DriverAssistRequestStatus.APPROVED) {
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_PENDING);
    }

    const offerKey = `assist:offer:${requestId}`;
    const raw = await this.redis.get(offerKey);
    if (!raw)
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    const offer = JSON.parse(raw) as { driverIds: string[]; expiresAt: string };
    if (!offer.driverIds.includes(driver.id)) {
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    }
    const expiresMs = new Date(offer.expiresAt).getTime();
    if (Date.now() > expiresMs) {
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    }
    if (
      typeof this.redis.sismember === 'function' &&
      (await this.redis.sismember(`assist:offer:${requestId}:declined`, driver.id))
    ) {
      throw new BadRequestException(DriverErrors.ASSIST_REQUEST_NOT_FOUND);
    }

    if (!accept) {
      const remainingTtl = Math.min(
        15,
        Math.max(1, Math.ceil((expiresMs - Date.now()) / 1000)),
      );
      if (typeof this.redis.sadd === 'function') {
        const declinedKey = `assist:offer:${requestId}:declined`;
        await this.redis.sadd(declinedKey, driver.id);
        if (typeof this.redis.expire === 'function') {
          await this.redis.expire(declinedKey, remainingTtl + 30);
        }
      }
      if (typeof this.redis.srem === 'function') {
        await this.redis.srem(`assist:driver-offers:${driver.id}`, requestId);
      }

      const declinedIds =
        typeof this.redis.smembers === 'function'
          ? new Set(
              await this.redis.smembers(`assist:offer:${requestId}:declined`),
            )
          : new Set([driver.id]);
      declinedIds.add(driver.id);
      const remaining = offer.driverIds.filter((id) => !declinedIds.has(id));
      if (remaining.length === 0) {
        await this.redis.del(offerKey);
      } else {
        await this.redis.set(
          offerKey,
          JSON.stringify({ ...offer, driverIds: remaining }),
          remainingTtl,
        );
      }
      return { declined: true };
    }

    return { acceptedDriverId: driver.id };
  }

  async getPendingAssistOffers(actor: JwtAccessPayload) {
    const driver = await this.prisma.driver.findUnique({
      where: { userId: actor.sub },
      select: { id: true },
    });
    if (!driver) throw new NotFoundException(DriverErrors.PROFILE_NOT_FOUND);

    const useIndexedLookup = typeof this.redis.smembers === 'function';
    const keys = useIndexedLookup
      ? (await this.redis.smembers(`assist:driver-offers:${driver.id}`)).map(
          (reqId) => `assist:offer:${reqId}`,
        )
      : await this.redis.scanKeys('assist:offer:*');
    const offers: Array<{
      id: string;
      requestId: string;
      orderId: string;
      orderNumber: string;
      deliveryGroupId: string | null;
      reason: string;
      proposedAssistFee: number;
      expiresAt: string;
      order: { id: string; orderNumber: string };
    }> = [];
    const needsHydration: string[] = [];
    const staleRequestIds: string[] = [];

    const raws =
      keys.length === 0
        ? []
        : typeof this.redis.mget === 'function'
          ? await this.redis.mget(keys)
          : await Promise.all(keys.map((key) => this.redis.get(key)));
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i];
      const requestId = key.replace('assist:offer:', '');
      const raw = raws[i];
      if (!raw) {
        staleRequestIds.push(requestId);
        continue;
      }
      try {
        const offer = JSON.parse(raw) as {
          driverIds?: string[];
          orderId: string;
          orderNumber?: string;
          deliveryGroupId?: string | null;
          reason?: string;
          proposedAssistFee?: number;
          expiresAt: string;
        };
        if (
          !offer.driverIds?.includes(driver.id) ||
          Date.now() > new Date(offer.expiresAt).getTime()
        ) {
          staleRequestIds.push(requestId);
          continue;
        }
        if (
          typeof this.redis.sismember === 'function' &&
          (await this.redis.sismember(
            `assist:offer:${requestId}:declined`,
            driver.id,
          ))
        ) {
          staleRequestIds.push(requestId);
          continue;
        }
        if (
          offer.orderNumber === undefined ||
          offer.proposedAssistFee === undefined
        ) {
          needsHydration.push(requestId);
        }
        const orderNumber = offer.orderNumber ?? '';
        offers.push({
          id: requestId,
          requestId,
          orderId: offer.orderId,
          orderNumber,
          deliveryGroupId: offer.deliveryGroupId ?? null,
          reason: offer.reason ?? '',
          proposedAssistFee: Number(offer.proposedAssistFee ?? 0),
          expiresAt: offer.expiresAt,
          order: { id: offer.orderId, orderNumber },
        });
      } catch {
        // ignore malformed offer
      }
    }

    if (
      needsHydration.length > 0 &&
      typeof this.prisma.driverAssistRequest?.findMany === 'function'
    ) {
      const dbRows = await this.prisma.driverAssistRequest.findMany({
        where: { id: { in: needsHydration } },
        select: {
          id: true,
          deliveryGroupId: true,
          reason: true,
          order: { select: { orderNumber: true } },
          deliveryGroup: { select: { deliveryFee: true, assistFee: true } },
        },
      });
      const byId = new Map(dbRows.map((r) => [r.id, r]));
      for (const offer of offers) {
        const row = byId.get(offer.requestId);
        if (!row) continue;
        const orderNumber = row.order?.orderNumber ?? offer.orderNumber;
        offer.orderNumber = orderNumber;
        offer.order = { id: offer.orderId, orderNumber };
        offer.deliveryGroupId = row.deliveryGroupId ?? offer.deliveryGroupId;
        offer.reason = row.reason ?? offer.reason;
        offer.proposedAssistFee = Number(
          row.deliveryGroup?.assistFee ?? row.deliveryGroup?.deliveryFee ?? 0,
        );
      }
    }

    if (
      useIndexedLookup &&
      staleRequestIds.length > 0 &&
      typeof this.redis.srem === 'function'
    ) {
      await this.redis
        .srem(`assist:driver-offers:${driver.id}`, ...staleRequestIds)
        .catch(() => undefined);
    }

    return offers;
  }

  async clearOffer(requestId: string): Promise<void> {
    try {
      const offerKey = `assist:offer:${requestId}`;
      if (
        typeof this.redis.get === 'function' &&
        typeof this.redis.srem === 'function'
      ) {
        const raw = await this.redis.get(offerKey);
        if (raw) {
          try {
            const parsed = JSON.parse(raw) as { driverIds?: string[] };
            if (Array.isArray(parsed.driverIds)) {
              await Promise.all(
                parsed.driverIds.map((dId) =>
                  this.redis.srem(`assist:driver-offers:${dId}`, requestId),
                ),
              );
            }
          } catch {
            // ignore malformed JSON
          }
        }
      }
      await this.redis.del(offerKey);
      await this.redis.del(`assist:offer:${requestId}:declined`);
    } catch (error) {
      this.logWarn(error);
    }
  }

  private async resolveAssistTargetLocation(request: {
    deliveryGroupId: string;
    orderId: string;
  }): Promise<{ primaryDriverId: string | null; lng: number; lat: number }> {
    const group = await this.prisma.orderDeliveryGroup.findUnique({
      where: { id: request.deliveryGroupId },
      select: { primaryDriverId: true },
    });
    const primaryDriverId = group?.primaryDriverId ?? null;
    let targetLng: number | null = null;
    let targetLat: number | null = null;

    if (group?.primaryDriverId) {
      const loc = await this.fetchDriverLocations([group.primaryDriverId]).then(
        (m) => m.get(group.primaryDriverId!),
      );
      if (loc) {
        targetLng = loc.lng;
        targetLat = loc.lat;
      }
    }
    if (targetLng == null) {
      const pickup =
        await this.locationRepository.getDeliveryGroupPickupLocation(
          request.deliveryGroupId,
        );
      if (pickup) {
        targetLng = pickup.lng;
        targetLat = pickup.lat;
      }
    }
    if (targetLng == null) {
      const ctx = await this.locationRepository.getOrderLocationContext(
        request.orderId,
      );
      if (ctx) {
        targetLng = ctx.lng;
        targetLat = ctx.lat;
      }
    }

    if (targetLng == null || targetLat == null) {
      throw new BadRequestException(DriverErrors.ASSIST_DRIVER_NOT_ELIGIBLE);
    }
    return { primaryDriverId, lng: targetLng, lat: targetLat };
  }

  private async findNearestEligibleAssistDrivers(
    request: { deliveryGroupId: string; orderId: string },
    limit: number,
  ): Promise<string[]> {
    const { primaryDriverId, lng, lat } =
      await this.resolveAssistTargetLocation(request);
    const settings = await this.platformSettings.getSettings();

    const orderRow =
      typeof this.prisma.order?.findUnique === 'function'
        ? await this.prisma.order.findUnique({
            where: { id: request.orderId },
            select: {
              type: true,
              requestedVehicleType: true,
              distanceKm: true,
            },
          })
        : null;

    const orderType = orderRow?.type ?? null;
    const orderDistanceKm = Number(orderRow?.distanceKm ?? 0);
    const shouldFilterByVehicle =
      orderType === OrderType.STANDARD ||
      orderType === OrderType.RIDE ||
      orderType === OrderType.CUSTOM_DELIVERY;
    const allowedOrderVehicles = shouldFilterByVehicle
      ? (resolveAllowedVehicleTypes(
          orderRow?.requestedVehicleType ?? null,
          orderDistanceKm,
          settings,
          orderType,
        ) as VehicleType[])
      : null;

    if (allowedOrderVehicles && allowedOrderVehicles.length === 0) {
      return [];
    }

    const rawMaxSearchRadiusKm = Number(settings?.driverSearchRadiusMaxKm ?? 15);
    const maxSearchRadiusKm =
      Number.isFinite(rawMaxSearchRadiusKm) && rawMaxSearchRadiusKm > 0
        ? Math.min(Math.max(rawMaxSearchRadiusKm, 1), 1500)
        : 15;
    let geoPreFilteredIds: string[] | null = null;
    if (typeof this.locationRepository?.georadiusDrivers === 'function') {
      const rawGeoLimit = Number(
        (settings as { driverSearchGeoCandidateLimit?: number } | null)
          ?.driverSearchGeoCandidateLimit ?? 200,
      );
      const geoCandidateLimit = Math.max(
        limit * 40,
        Number.isFinite(rawGeoLimit) && rawGeoLimit > 0
          ? Math.min(Math.floor(rawGeoLimit), 2000)
          : 200,
      );
      const geoHits = await this.locationRepository.georadiusDrivers(
        lng,
        lat,
        maxSearchRadiusKm,
        geoCandidateLimit,
      );
      let filteredIds = geoHits
        .map((h) => h.member)
        .filter((id) => id !== primaryDriverId);
      if (
        filteredIds.length > 0 &&
        typeof this.locationRepository.filterFreshDriverIds === 'function'
      ) {
        const freshSet =
          await this.locationRepository.filterFreshDriverIds(filteredIds);
        filteredIds = filteredIds.filter((id) => freshSet.has(id));
      }
      if (filteredIds.length === 0) {
        return [];
      }
      geoPreFilteredIds = filteredIds;
    }

    const candidates = await this.prisma.driver.findMany({
      where: {
        ...(geoPreFilteredIds && geoPreFilteredIds.length > 0
          ? { id: { in: geoPreFilteredIds } }
          : primaryDriverId
            ? { NOT: { id: primaryDriverId } }
            : {}),
        status: { in: [DriverStatus.ONLINE, DriverStatus.BUSY] },
        isApproved: true,
        deletedAt: null,
        hasUnpaidCommission: false,
        ...(allowedOrderVehicles
          ? { vehicleType: { in: allowedOrderVehicles } }
          : {}),
      },
      select: { id: true, vehicleType: true },
      take: 500,
    });
    const vehicleFilteredCandidates = shouldFilterByVehicle
      ? candidates.filter((c) =>
          isDriverVehicleEligibleForOrder({
            orderType,
            requestedVehicleType: orderRow?.requestedVehicleType ?? null,
            driverVehicleType: c.vehicleType,
            orderDistanceKm,
            settings,
          }),
        )
      : candidates;
    if (vehicleFilteredCandidates.length === 0) return [];
    const candidateIds = vehicleFilteredCandidates.map((c) => c.id);

    const busyGroupDrivers = await this.prisma.orderDeliveryGroup.findMany({
      where: {
        id: { not: request.deliveryGroupId },
        OR: [
          { primaryDriverId: { in: candidateIds } },
          { assistDriverId: { in: candidateIds } },
        ],
        status: {
          notIn: [DeliveryGroupStatus.DELIVERED, DeliveryGroupStatus.CANCELLED],
        },
      },
      select: { primaryDriverId: true, assistDriverId: true },
    });
    const busyIds = new Set<string>();
    for (const g of busyGroupDrivers) {
      if (g.primaryDriverId) busyIds.add(g.primaryDriverId);
      if (g.assistDriverId) busyIds.add(g.assistDriverId);
    }

    const freeCandidateIds = candidateIds.filter((id) => !busyIds.has(id));
    if (freeCandidateIds.length === 0) return [];

    const candidateVehicleById = new Map(
      vehicleFilteredCandidates.map((c) => [c.id, c.vehicleType]),
    );
    const shiftRequiredCandidateIds = freeCandidateIds.filter((id) =>
      requiresActiveShiftForOrderType(
        settings.driverShiftsEnabled,
        orderRow?.type ?? null,
        candidateVehicleById.get(id),
      ),
    );
    let activeShiftDriverIds: Set<string> | null = null;
    if (
      shiftRequiredCandidateIds.length > 0 &&
      typeof this.prisma.driverShift?.findMany === 'function'
    ) {
      const activeShifts = await this.prisma.driverShift.findMany({
        where: {
          driverId: { in: shiftRequiredCandidateIds },
          status: DriverShiftStatus.ACTIVE,
        },
        select: { driverId: true },
      });
      activeShiftDriverIds = new Set(activeShifts.map((s) => s.driverId));
    }

    const locations = await this.fetchDriverLocations(freeCandidateIds);
    const eligible: { id: string; distance: number }[] = [];
    for (const candidateId of freeCandidateIds) {
      const ll = locations.get(candidateId);
      if (!ll) continue;
      const dist = haversineKm({ lng: ll.lng, lat: ll.lat }, { lng, lat });
      if (!Number.isFinite(dist) || dist > maxSearchRadiusKm) continue;
      const candidateRequiresShift = requiresActiveShiftForOrderType(
        settings.driverShiftsEnabled,
        orderRow?.type ?? null,
        candidateVehicleById.get(candidateId),
      );
      if (candidateRequiresShift) {
        if (activeShiftDriverIds !== null) {
          if (!activeShiftDriverIds.has(candidateId)) continue;
        } else {
          const shift = await this.prisma.driverShift.findFirst({
            where: { driverId: candidateId, status: DriverShiftStatus.ACTIVE },
            select: { id: true },
          });
          if (!shift) continue;
        }
      }
      eligible.push({ id: candidateId, distance: dist });
    }
    eligible.sort((a, b) => a.distance - b.distance);
    return eligible.slice(0, limit).map((e) => e.id);
  }

  private async fetchDriverLocations(
    driverIds: string[],
  ): Promise<Map<string, { lng: number; lat: number }>> {
    if (driverIds.length === 0) return new Map();

    const map = new Map<string, { lng: number; lat: number }>();

    // Prefer live Redis GPS coordinates first (real-time WS pings write to
    // Redis Geo rather than Postgres drivers.lastLocation).
    if (typeof this.locationRepository?.getLiveDriverLocations === 'function') {
      const live = await this.locationRepository.getLiveDriverLocations(
        driverIds,
      );
      for (const [id, loc] of live.entries()) {
        if (loc.isFresh) {
          map.set(id, { lng: loc.lng, lat: loc.lat });
        }
      }
    }

    const missingIds = driverIds.filter((id) => !map.has(id));
    if (missingIds.length === 0) return map;

    if (
      typeof this.locationRepository?.getPersistedDriverLocations === 'function'
    ) {
      const persisted =
        await this.locationRepository.getPersistedDriverLocations(missingIds);
      for (const [id, loc] of persisted.entries()) {
        map.set(id, loc);
      }
      return map;
    }

    const rows = await this.prisma.$queryRaw<
      Array<{ id: string; lng: number; lat: number }>
    >`
      SELECT id, ST_X("lastLocation"::geometry) AS lng, ST_Y("lastLocation"::geometry) AS lat
      FROM drivers WHERE id IN (${Prisma.join(missingIds)})`;
    for (const r of rows) {
      if (r.lng != null && r.lat != null) {
        map.set(r.id, { lng: Number(r.lng), lat: Number(r.lat) });
      }
    }
    return map;
  }

  private logWarn(error: unknown) {
    this.logger.warn(
      `Assist matching side-effect failed: ${error instanceof Error ? error.message : String(error)}`,
    );
  }
}
