import { Injectable, Logger, Optional } from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { v4 as uuidv4 } from 'uuid';
import {
  DeliveryGroupStatus,
  DispatchStatus,
  DriverShiftStatus,
  DriverStatus,
  OrderStatus,
  OrderType,
} from '@prisma/client';
import {
  EVENT_JOBS,
  ORDER_JOBS,
  QUEUES,
} from '../../infrastructure/queue/queues.constants';
import { EVENTS } from '../../common/events/event-names';
import {
  OrderDispatchCancelledEvent,
  OrderDispatchRespondedEvent,
  OrderStatusChangedEvent,
} from '../../common/events';
import { OutboxService } from '../../infrastructure/outbox/outbox.service';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import { LocationRepository } from '../location/location.repository';
import {
  buildVehicleAvailabilitySettings,
  isDriverVehicleEligibleForOrder,
  isValidRegisteredVehicleType,
  isVehicleTypeAllowedForOrderType,
} from '../location/driver-geo-search.service';
import { OrderWorkflowDispatcher } from '../../common/orders/order-workflow.dispatcher';
import { enqueueDispatchWaveSafely } from '../../common/orders/dispatch-wave.helper';
import { computeSearchWaveRadiusKm } from '../orders/helpers/order-pricing.helper';
import { DriverWorkloadHelper } from '../../common/orders/driver-workload.helper';
import { DRIVER_ACTIVE_ORDER_STATUSES } from '../../common/orders/order-status.constants';
import { requiresActiveShiftForOrderType } from '../../common/orders/money.helper';
import { OrderErrors } from '../../common/constants/response.constants';
import {
  recordOrderStatusEventIdempotent,
  systemActorSnapshot,
} from '../orders/helpers/order-actor.helper';
import {
  DispatchBroadcastPayload,
  DispatchCandidateOffer,
  DispatchRepository,
} from './dispatch.repository';
import { DispatchSearchTracker } from './dispatch-search-tracker.service';
import { DriverSearchPhase } from './dispatch-search.types';

const DRIVER_ASSIGNABLE_STATUSES: DriverStatus[] = [
  DriverStatus.ONLINE,
  DriverStatus.BUSY,
];

/**
 * Owns dispatch lifecycle resolution after broadcast:
 * driver acceptance, driver rejection & early retry, offer expiry, and active
 * dispatch cancellation.
 */
@Injectable()
export class DispatchLifecycleService {
  private readonly logger = new Logger(DispatchLifecycleService.name);

  constructor(
    private readonly dispatchRepository: DispatchRepository,
    private readonly platformSettings: PlatformSettingsService,
    private readonly eventEmitter: EventEmitter2,
    private readonly prisma: PrismaService,
    private readonly locationRepository: LocationRepository,
    @InjectQueue(QUEUES.DISPATCH) private readonly dispatchQueue: Queue,
    @InjectQueue(QUEUES.EVENTS) private readonly eventsQueue: Queue,
    private readonly outbox: OutboxService,
    private readonly workflowDispatcher: OrderWorkflowDispatcher,
    private readonly driverWorkload: DriverWorkloadHelper,
    @Optional() private readonly searchTracker?: DispatchSearchTracker,
  ) {}

  // ─── Handle expiry ────────────────────────────────────────────────────────

  async handleExpiry(payload: {
    dispatchId: string;
    orderId: string;
    orderNumber: string;
    attempt: number;
    excludeDriverIds: string[];
    deliveryGroupId?: string | null;
  }): Promise<void> {
    const { dispatchId, orderId, orderNumber, attempt, excludeDriverIds } =
      payload;

    const dispatchData = await this.dispatchRepository.getBroadcast(dispatchId);
    if (!dispatchData) return;

    const groupScope =
      dispatchData.deliveryGroupId ??
      payload.deliveryGroupId ??
      dispatchData.candidates?.[0]?.deliveryGroupId ??
      orderId;
    const expiryScope = groupScope;

    if (await this.isTargetTerminal(orderId, groupScope)) {
      await this.cleanupTerminatedBroadcast(dispatchId, expiryScope);
      return;
    }

    const stillOwner = await this.dispatchRepository.releaseActiveClaim(
      expiryScope,
      dispatchId,
    );
    await this.dispatchRepository.deleteBroadcast(dispatchId);

    if (!stillOwner) {
      this.logger.warn(
        `Dispatch ${dispatchId} expired after another round or transition already released ${expiryScope}; skipping expiry penalties and retry`,
      );
      return;
    }

    await this.dispatchRepository.deleteDispatchState(expiryScope);

    const rejectedBy =
      await this.dispatchRepository.getRejectedDriverIds(dispatchId);
    await this.dispatchRepository.deleteRejectedSet(dispatchId);

    const candidates = dispatchData.candidates || [];
    await this.dispatchRepository.removeDispatchForCandidates(
      candidates,
      dispatchId,
    );

    const unresponded = candidates.filter(
      (c) => !rejectedBy.includes(c.driverId),
    );
    await this.recordExpiredRound(
      unresponded,
      dispatchData,
      orderId,
      dispatchId,
    );

    this.logger.log(
      `Dispatch ${dispatchId} expired — retrying for order ${orderId} (attempt ${attempt + 1})`,
    );

    const settings = await this.platformSettings.getSettings();
    const acceptTimeoutSecs = Math.min(
      Math.max(
        Math.floor(Number(settings.driverAcceptTimeoutSecs ?? 30)) || 30,
        5,
      ),
      600,
    );
    await this.dispatchRepository.saveDispatchState(
      expiryScope,
      { attempt: attempt + 1, excludeDriverIds },
      acceptTimeoutSecs * 60,
    );

    const nextRadiusKm = computeSearchWaveRadiusKm(
      settings.driverSearchRadiusKm,
      settings.driverSearchRadiusStepKm,
      settings.driverSearchRadiusMaxKm,
      attempt + 1,
    );
    await this.searchTracker?.publishPhase({
      orderId,
      orderNumber,
      orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
      phase: DriverSearchPhase.NO_DRIVERS_IN_WAVE,
      attempt: attempt + 1,
      maxAttempts: Math.min(
        Math.max(
          Math.floor(Number(settings.driverSearchMaxAttempts ?? 5)) || 5,
          1,
        ),
        50,
      ),
      radiusKm: nextRadiusKm,
      maxRadiusKm: Number(settings.driverSearchRadiusMaxKm ?? nextRadiusKm),
      contactedCount: 0,
      waveExpiresAt: null,
      searchTimeoutSecs: acceptTimeoutSecs,
    });

    await enqueueDispatchWaveSafely(
      this.dispatchQueue,
      {
        orderId,
        orderNumber,
        attempt: attempt + 1,
        excludeDriverIds,
        deliveryGroupId: groupScope,
      },
      {
        jobId: `dispatch-wave-${expiryScope}-${attempt + 1}`,
        removeOnComplete: true,
      },
    );
  }

  // ─── Handle acceptance ────────────────────────────────────────────────────

  async handleAcceptance(
    dispatchId: string,
    driverId: string,
  ): Promise<boolean> {
    const validated = await this.validateAcceptanceRequest(
      dispatchId,
      driverId,
    );
    if (!validated) return false;

    const {
      dispatchData,
      candidate,
      rejectedBy,
      order,
      group,
      groupId,
      singleVendorId,
      orderDistanceKm,
      totalDistanceKm,
      pickupLocation,
      dropoffLocation,
    } = validated;
    const { nextGroupStatus, nextOrderStatus } = this.resolveAcceptanceStatuses(
      order,
      group,
    );
    const losingCandidates = (dispatchData.candidates || []).filter(
      (c) => c.driverId !== driverId && !rejectedBy.includes(c.driverId),
    );
    const vendorUserIds = await this.resolveVendorUserIds(order.id);
    const acceptScope = groupId;

    const assignedRevision = await this.commitAcceptanceTransaction({
      dispatchId,
      dispatchData,
      candidate,
      driverId,
      order,
      groupId,
      singleVendorId,
      nextGroupStatus,
      nextOrderStatus,
      orderDistanceKm,
      totalDistanceKm,
      pickupLocation,
      dropoffLocation,
      vendorUserIds,
      losingCandidates,
      acceptScope,
    });

    await this.cleanupAcceptanceRedis(
      dispatchId,
      acceptScope,
      dispatchData.candidates || [],
    );

    await this.searchTracker?.publishPhase({
      orderId: order.id,
      orderNumber: order.orderNumber,
      orderStatus: nextOrderStatus,
      revision: assignedRevision,
      customerUserId: order.customer?.userId,
      phase: DriverSearchPhase.DRIVER_FOUND,
      waveExpiresAt: null,
    });

    this.logger.log(
      `Driver ${driverId} accepted dispatch ${dispatchId} for order ${order.orderNumber}`,
    );

    for (const c of losingCandidates) {
      this.eventEmitter.emit(
        EVENTS.ORDER_DISPATCH_CANCELLED,
        new OrderDispatchCancelledEvent(dispatchId, order.id, c.userId),
      );
    }

    await this.publishAcceptanceTransition({
      order,
      singleVendorId,
      nextStatus: nextOrderStatus,
      vendorUserIds,
      driverId,
      driverUserId: candidate.userId,
      assignedRevision,
    });

    return true;
  }

  // ─── Handle rejection ─────────────────────────────────────────────────────

  async handleRejection(dispatchId: string, driverId: string): Promise<void> {
    const dispatchData = await this.dispatchRepository.getBroadcast(dispatchId);
    if (!dispatchData) return;

    if (Date.now() > new Date(dispatchData.expiresAt).getTime()) {
      this.logger.warn(
        `Driver ${driverId} attempted to reject dispatch ${dispatchId} past expiresAt`,
      );
      return;
    }

    const orderId = dispatchData.orderId;
    const candidate = (dispatchData.candidates || []).find(
      (c) => c.driverId === driverId,
    );
    if (!candidate) return;

    const added = await this.dispatchRepository.markCandidateRejected(
      dispatchId,
      driverId,
    );
    if (added === 0) {
      const existing = await this.prisma.orderDispatch.findFirst({
        where: {
          orderId,
          ...(candidate.deliveryGroupId
            ? { deliveryGroupId: candidate.deliveryGroupId }
            : {}),
          driverId,
          status: DispatchStatus.REJECTED,
        },
      });
      if (existing) return;
    }

    await this.dispatchRepository.removeDriverPending(driverId, dispatchId);

    const ttl = Math.max(
      1,
      Math.floor(
        (new Date(dispatchData.expiresAt).getTime() - Date.now()) / 1000,
      ) + 60,
    );
    await this.dispatchRepository.refreshRejectedSetTtl(dispatchId, ttl);

    await this.prisma.orderDispatch.create({
      data: {
        id: uuidv4(),
        orderId,
        driverId,
        driverShiftId: candidate.driverShiftId,
        deliveryGroupId: candidate.deliveryGroupId,
        type: dispatchData.type,
        distanceKm: candidate.distanceKm,
        estimatedEarnings: candidate.estimatedEarnings,
        status: DispatchStatus.REJECTED,
        expiresAt: new Date(dispatchData.expiresAt),
      },
    });

    if (candidate.driverShiftId) {
      if (typeof this.prisma.driverShift.updateMany === 'function') {
        await this.prisma.driverShift.updateMany({
          where: { id: candidate.driverShiftId },
          data: { rejectedDispatches: { increment: 1 } },
        });
      } else {
        await this.prisma.driverShift.update({
          where: { id: candidate.driverShiftId },
          data: { rejectedDispatches: { increment: 1 } },
        });
      }
    }

    this.logger.log(
      `Driver ${driverId} rejected dispatch ${dispatchId} for order ${orderId}`,
    );

    await this.searchTracker?.publishPhase({
      orderId,
      orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
      phase: DriverSearchPhase.WAITING_DRIVER_RESPONSE,
      newlyRejectedDriverIds: [driverId],
    });

    const totalRejected =
      await this.dispatchRepository.getRejectedCount(dispatchId);
    if (totalRejected >= dispatchData.candidates.length) {
      await this.triggerEarlyRetryIfAllRejected(
        dispatchId,
        orderId,
        dispatchData,
        candidate.deliveryGroupId ?? dispatchData.deliveryGroupId ?? null,
      );
    }
  }

  // ─── Cancel active dispatch ───────────────────────────────────────────────

  async cancelActiveDispatch(orderId: string): Promise<void> {
    const [order, groups] = await Promise.all([
      this.prisma.order.findUnique({
        where: { id: orderId },
        select: { status: true },
      }),
      this.prisma.orderDeliveryGroup.findMany({
        where: { orderId },
        select: { id: true, primaryDriverId: true, status: true },
      }),
    ]);

    const isOrderTerminal =
      !order ||
      order.status === OrderStatus.CANCELLED ||
      order.status === OrderStatus.DELIVERED;

    const scopes =
      isOrderTerminal || groups.length === 0
        ? [orderId, ...groups.map((g) => g.id)]
        : groups
            .filter(
              (g) =>
                g.primaryDriverId != null ||
                g.status === DeliveryGroupStatus.CANCELLED ||
                g.status === DeliveryGroupStatus.DELIVERED,
            )
            .map((g) => g.id);

    if (scopes.length === 0) return;

    const activeDispatchIds = (
      await Promise.all(
        scopes.map((scope) => this.dispatchRepository.getActiveClaim(scope)),
      )
    ).filter((id): id is string => Boolean(id));

    await Promise.all(
      activeDispatchIds.map((id) => this.cancelDispatchById(id, orderId)),
    );

    // Also purge any delayed retry wave jobs and leftover dispatch state for
    // every resolved scope (e.g., when an admin manually assigns a driver while
    // the order is waiting between wave attempts with no active broadcast).
    await Promise.all(
      scopes.map((scope) => this.cleanupPendingWavesForScope(scope)),
    );
  }

  private async cleanupPendingWavesForScope(scope: string): Promise<void> {
    const candidateAttempts = new Set<number>([1]);
    if (typeof this.dispatchRepository.readDispatchState === 'function') {
      try {
        const state = await this.dispatchRepository.readDispatchState(scope);
        if (state && Number.isFinite(state.attempt) && state.attempt > 0) {
          candidateAttempts.add(state.attempt);
          if (state.attempt > 1) candidateAttempts.add(state.attempt - 1);
          candidateAttempts.add(state.attempt + 1);
        }
      } catch {
        // best-effort state lookup
      }
    }

    if (typeof this.dispatchQueue?.getJob === 'function') {
      await Promise.all(
        Array.from(candidateAttempts).map(async (attempt) => {
          try {
            const job = await this.dispatchQueue.getJob(
              `dispatch-wave-${scope}-${attempt}`,
            );
            if (!job) return;
            const state =
              typeof job.getState === 'function'
                ? await job.getState().catch(() => null)
                : null;
            if (!state || state === 'delayed' || state === 'waiting') {
              await job.remove().catch(() => undefined);
            }
          } catch {
            // best-effort cleanup
          }
        }),
      );
    }

    if (typeof this.dispatchRepository.deleteDispatchState === 'function') {
      await this.dispatchRepository
        .deleteDispatchState(scope)
        .catch(() => undefined);
    }
  }

  // ─── Private lifecycle helpers ────────────────────────────────────────────

  private async isTargetTerminal(
    orderId: string,
    groupScope: string | null,
  ): Promise<boolean> {
    const orderRow = await this.prisma.order.findUnique({
      where: { id: orderId },
      select: { status: true },
    });
    if (
      !orderRow ||
      orderRow.status === OrderStatus.CANCELLED ||
      orderRow.status === OrderStatus.DELIVERED
    ) {
      return true;
    }

    if (!groupScope) return false;
    const groupRow = await this.prisma.orderDeliveryGroup.findUnique({
      where: { id: groupScope },
      select: { status: true, primaryDriverId: true },
    });
    return Boolean(
      groupRow &&
        (groupRow.primaryDriverId != null ||
          groupRow.status === DeliveryGroupStatus.CANCELLED ||
          groupRow.status === DeliveryGroupStatus.DELIVERED),
    );
  }

  private async cleanupTerminatedBroadcast(
    dispatchId: string,
    scope: string,
  ): Promise<void> {
    await this.dispatchRepository.deleteBroadcast(dispatchId);
    const owner = await this.dispatchRepository.releaseActiveClaim(
      scope,
      dispatchId,
    );
    if (owner) await this.dispatchRepository.deleteDispatchState(scope);
  }

  private async partitionExpiredCandidates(
    unresponded: DispatchCandidateOffer[],
    dispatchData: DispatchBroadcastPayload,
  ): Promise<{
    expired: DispatchCandidateOffer[];
    ineligible: DispatchCandidateOffer[];
  }> {
    const settings = await this.platformSettings.getSettings();
    const maxActiveOrders = Number(settings.maxActiveOrdersPerDriver ?? 1);
    const requireActiveShift = requiresActiveShiftForOrderType(
      settings.driverShiftsEnabled,
      dispatchData.type,
      dispatchData.requestedVehicleType,
    );
    const candidateIds = Array.from(
      new Set(unresponded.map((c) => c.driverId)),
    );
    const candidateIdSet = new Set(candidateIds);
    const needsShiftLookup =
      requireActiveShift || unresponded.some((c) => c.driverShiftId != null);

    const [drivers, activeGroups, activeShifts] = await Promise.all([
      this.prisma.driver.findMany({
        where: { id: { in: candidateIds } },
        select: {
          id: true,
          status: true,
          isApproved: true,
          deletedAt: true,
          hasUnpaidCommission: true,
          vehicleType: true,
        },
      }),
      this.prisma.orderDeliveryGroup.findMany({
        where: {
          status: {
            notIn: [
              DeliveryGroupStatus.CANCELLED,
              DeliveryGroupStatus.DELIVERED,
            ],
          },
          OR: [
            { primaryDriverId: { in: candidateIds } },
            { assistDriverId: { in: candidateIds } },
          ],
        },
        select: { primaryDriverId: true, assistDriverId: true },
      }),
      needsShiftLookup
        ? this.prisma.driverShift.findMany({
            where: {
              driverId: { in: candidateIds },
              status: DriverShiftStatus.ACTIVE,
            },
            select: { id: true, driverId: true },
          })
        : Promise.resolve([]),
    ]);

    const driverById = new Map(drivers.map((d) => [d.id, d]));
    const activeUnitsByDriver = new Map<string, number>();
    for (const g of activeGroups) {
      if (g.primaryDriverId && candidateIdSet.has(g.primaryDriverId)) {
        activeUnitsByDriver.set(
          g.primaryDriverId,
          (activeUnitsByDriver.get(g.primaryDriverId) ?? 0) + 1,
        );
      }
      if (
        g.assistDriverId &&
        g.assistDriverId !== g.primaryDriverId &&
        candidateIdSet.has(g.assistDriverId)
      ) {
        activeUnitsByDriver.set(
          g.assistDriverId,
          (activeUnitsByDriver.get(g.assistDriverId) ?? 0) + 1,
        );
      }
    }

    const activeShiftIds = new Set(activeShifts.map((s) => s.id));
    const driversWithActiveShift = new Set(
      activeShifts.map((s) => s.driverId),
    );

    const isRideDispatch = dispatchData.type === OrderType.RIDE;
    const allowsStacking = maxActiveOrders > 1 && !isRideDispatch;

    const driversWithActiveRide = new Set<string>();
    if (
      allowsStacking &&
      typeof this.prisma.orderDeliveryGroup?.findMany === 'function'
    ) {
      const activeRideGroups = await this.prisma.orderDeliveryGroup.findMany({
        where: {
          OR: [
            { primaryDriverId: { in: candidateIds } },
            { assistDriverId: { in: candidateIds } },
          ],
          status: {
            notIn: [DeliveryGroupStatus.CANCELLED, DeliveryGroupStatus.DELIVERED],
          },
          order: { type: OrderType.RIDE },
        },
        select: { primaryDriverId: true, assistDriverId: true },
      });
      for (const rg of activeRideGroups) {
        if (rg.primaryDriverId) driversWithActiveRide.add(rg.primaryDriverId);
        if (rg.assistDriverId) driversWithActiveRide.add(rg.assistDriverId);
      }
    }

    const expired: DispatchCandidateOffer[] = [];
    const ineligible: DispatchCandidateOffer[] = [];

    for (const candidate of unresponded) {
      const driver = driverById.get(candidate.driverId);
      const activeUnits = activeUnitsByDriver.get(candidate.driverId) ?? 0;
      const canTakeAnotherOrder = allowsStacking
        ? activeUnits < maxActiveOrders &&
          !driversWithActiveRide.has(candidate.driverId)
        : activeUnits === 0;
      const statusEligible =
        driver != null &&
        driver.deletedAt == null &&
        driver.isApproved === true &&
        driver.hasUnpaidCommission === false &&
        (driver.status === DriverStatus.ONLINE ||
          driver.status === DriverStatus.BUSY ||
          (allowsStacking && driver.status === DriverStatus.ON_DELIVERY));
      const vehicleEligible =
        driver != null &&
        (driver.vehicleType === undefined ||
          (isValidRegisteredVehicleType(driver.vehicleType) &&
            isVehicleTypeAllowedForOrderType(
              dispatchData.type,
              driver.vehicleType,
            ) &&
            (!dispatchData.requestedVehicleType ||
              driver.vehicleType === dispatchData.requestedVehicleType)));
      const candidateRequiresActiveShift = requiresActiveShiftForOrderType(
        settings.driverShiftsEnabled,
        dispatchData.type,
        driver?.vehicleType ?? dispatchData.requestedVehicleType,
      );
      const shiftEligible =
        (!candidate.driverShiftId || activeShiftIds.has(candidate.driverShiftId)) &&
        (!candidateRequiresActiveShift || driversWithActiveShift.has(candidate.driverId));

      if (statusEligible && vehicleEligible && canTakeAnotherOrder && shiftEligible) {
        expired.push(candidate);
      } else {
        ineligible.push(candidate);
      }
    }

    return { expired, ineligible };
  }

  private async recordExpiredRound(
    unresponded: DispatchCandidateOffer[],
    dispatchData: DispatchBroadcastPayload,
    orderId: string,
    dispatchId: string,
  ): Promise<void> {
    if (unresponded.length === 0) return;

    const { expired, ineligible } = await this.partitionExpiredCandidates(
      unresponded,
      dispatchData,
    );
    const expiresAt = new Date(dispatchData.expiresAt);

    if (ineligible.length > 0) {
      await this.dispatchRepository.createTerminalRecords(this.prisma, {
        orderId,
        type: dispatchData.type,
        expiresAt,
        candidates: ineligible,
        status: DispatchStatus.CANCELLED,
      });

      for (const candidate of ineligible) {
        this.eventEmitter.emit(
          EVENTS.ORDER_DISPATCH_CANCELLED,
          new OrderDispatchCancelledEvent(dispatchId, orderId, candidate.userId),
        );
      }
    }

    if (expired.length === 0) return;

    await this.dispatchRepository.createTerminalRecords(this.prisma, {
      orderId,
      type: dispatchData.type,
      expiresAt,
      candidates: expired,
      status: DispatchStatus.EXPIRED,
    });

    const shiftIds = expired
      .map((c) => c.driverShiftId)
      .filter((id): id is string => id != null);
    if (shiftIds.length > 0) {
      await this.prisma.driverShift.updateMany({
        where: { id: { in: shiftIds } },
        data: { expiredDispatches: { increment: 1 } },
      });
    }

    for (const candidate of expired) {
      this.eventEmitter.emit(
        EVENTS.ORDER_DISPATCH_CANCELLED,
        new OrderDispatchCancelledEvent(dispatchId, orderId, candidate.userId),
      );
      this.eventEmitter.emit(
        EVENTS.ORDER_DISPATCH_RESPONDED,
        new OrderDispatchRespondedEvent(
          dispatchId,
          orderId,
          candidate.driverId,
          DispatchStatus.EXPIRED,
        ),
      );
    }
  }

  private async validateAcceptanceRequest(
    dispatchId: string,
    driverId: string,
  ) {
    const dispatchData = await this.dispatchRepository.getBroadcast(dispatchId);
    if (!dispatchData) {
      this.logger.warn(
        `Driver ${driverId} attempted to accept expired dispatch ${dispatchId}`,
      );
      return null;
    }

    if (Date.now() > new Date(dispatchData.expiresAt).getTime()) {
      this.logger.warn(
        `Driver ${driverId} attempted to accept dispatch ${dispatchId} past expiresAt`,
      );
      return null;
    }

    const candidate = (dispatchData.candidates || []).find(
      (c) => c.driverId === driverId,
    );
    if (!candidate) {
      this.logger.warn(
        `Driver ${driverId} not found in dispatch ${dispatchId}`,
      );
      return null;
    }

    const rejectedBy =
      await this.dispatchRepository.getRejectedDriverIds(dispatchId);
    if (rejectedBy.includes(driverId)) {
      this.logger.warn(
        `Driver ${driverId} already rejected dispatch ${dispatchId} but tried to accept.`,
      );
      throw new Error(OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED);
    }

    const order = await this.prisma.order.findUnique({
      where: { id: dispatchData.orderId },
      select: {
        id: true,
        orderNumber: true,
        type: true,
        requestedVehicleType: true,
        status: true,
        paymentMethod: true,
        paymentStatus: true,
        upfrontAmount: true,
        customerId: true,
        distanceKm: true,
        customer: { select: { userId: true } },
        vendorFulfillments: {
          select: {
            id: true,
            vendorId: true,
            vendorBranchId: true,
            status: true,
            groups: {
              select: { deliveryGroupId: true },
            },
          },
        },
        deliveryGroups: {
          select: {
            id: true,
            status: true,
            primaryDriverId: true,
          },
        },
      },
    });

    const groupId = candidate.deliveryGroupId ?? dispatchData.deliveryGroupId;
    const group = order?.deliveryGroups?.find((g) => g.id === groupId) ?? null;

    if (
      !order ||
      !group ||
      group.primaryDriverId != null ||
      order.status === OrderStatus.CANCELLED ||
      order.status === OrderStatus.DELIVERED ||
      group.status === DeliveryGroupStatus.CANCELLED ||
      group.status === DeliveryGroupStatus.DELIVERED
    ) {
      return null;
    }

    const [dispatchContext, pickup] = await Promise.all([
      this.locationRepository.getOrderLocationContext(order.id),
      order.type === OrderType.STANDARD
        ? this.locationRepository.getDeliveryGroupPickupLocation(groupId)
        : Promise.resolve(null),
    ]);
    if (!dispatchContext) return null;

    const pickupLng = pickup?.lng ?? dispatchContext.lng;
    const pickupLat = pickup?.lat ?? dispatchContext.lat;

    const orderDistanceKm = await this.locationRepository.getDistanceKm(
      pickupLng,
      pickupLat,
      dispatchContext.deliveryLng,
      dispatchContext.deliveryLat,
    );

    const uniqueVendorIds = Array.from(
      new Set(order.vendorFulfillments.map((f) => f.vendorId)),
    );
    const singleVendorId =
      uniqueVendorIds.length === 1 ? uniqueVendorIds[0] : null;

    return {
      dispatchData,
      candidate,
      rejectedBy,
      order,
      group,
      groupId,
      singleVendorId,
      orderDistanceKm,
      totalDistanceKm: Number(candidate.distanceKm) + orderDistanceKm,
      pickupLocation:
        pickupLng != null && pickupLat != null
          ? { lng: Number(pickupLng), lat: Number(pickupLat) }
          : null,
      dropoffLocation:
        dispatchContext.deliveryLng != null &&
        dispatchContext.deliveryLat != null
          ? {
              lng: Number(dispatchContext.deliveryLng),
              lat: Number(dispatchContext.deliveryLat),
            }
          : null,
    };
  }

  private resolveAcceptanceStatuses(
    order: {
      status: OrderStatus;
      paymentMethod: string;
      paymentStatus: string;
      upfrontAmount: unknown;
      vendorFulfillments: Array<{
        status: string;
        groups: Array<{ deliveryGroupId: string }>;
      }>;
    },
    group: { id: string; status: DeliveryGroupStatus },
  ): { nextGroupStatus: DeliveryGroupStatus; nextOrderStatus: OrderStatus } {
    // Upfront deposits (high-value COD) require payment BEFORE pickup.
    // Mobile wallet orders without an upfront deposit proceed normally through
    // pickup and enter PENDING_PAYMENT when the driver arrives at the customer.
    const awaitingPayment =
      (Number(order.upfrontAmount ?? 0) > 0 ||
        order.status === OrderStatus.PENDING_PAYMENT) &&
      order.paymentStatus !== 'COMPLETED';

    if (awaitingPayment) {
      return {
        nextGroupStatus: DeliveryGroupStatus.PENDING_PAYMENT,
        nextOrderStatus: OrderStatus.PENDING_PAYMENT,
      };
    }

    const groupActiveFulfillments = order.vendorFulfillments.filter(
      (f) =>
        f.groups.some((g) => g.deliveryGroupId === group.id) &&
        f.status !== 'CANCELLED' &&
        f.status !== 'REJECTED',
    );
    const allGroupReady =
      groupActiveFulfillments.length > 0 &&
      groupActiveFulfillments.every((f) => f.status === 'READY_FOR_PICKUP');
    const anyGroupPreparingOrReady = groupActiveFulfillments.some(
      (f) => f.status === 'PREPARING' || f.status === 'READY_FOR_PICKUP',
    );

    const nextGroupStatus =
      allGroupReady || group.status === DeliveryGroupStatus.READY_FOR_PICKUP
        ? DeliveryGroupStatus.READY_FOR_PICKUP
        : anyGroupPreparingOrReady ||
            group.status === DeliveryGroupStatus.PREPARING
          ? DeliveryGroupStatus.PREPARING
          : DeliveryGroupStatus.DRIVER_ASSIGNED;

    let nextOrderStatus: OrderStatus;
    if (
      order.status === OrderStatus.PARTIALLY_PICKED_UP ||
      order.status === OrderStatus.PICKED_UP
    ) {
      nextOrderStatus = order.status;
    } else {
      const orderActiveFulfillments = order.vendorFulfillments.filter(
        (f) => f.status !== 'CANCELLED' && f.status !== 'REJECTED',
      );
      const allOrderReady =
        orderActiveFulfillments.length > 0 &&
        orderActiveFulfillments.every((f) => f.status === 'READY_FOR_PICKUP');
      const anyOrderPreparingOrReady = orderActiveFulfillments.some(
        (f) => f.status === 'PREPARING' || f.status === 'READY_FOR_PICKUP',
      );

      if (allOrderReady || order.status === OrderStatus.READY_FOR_PICKUP) {
        nextOrderStatus = OrderStatus.READY_FOR_PICKUP;
      } else if (
        anyOrderPreparingOrReady ||
        order.status === OrderStatus.PREPARING
      ) {
        nextOrderStatus = OrderStatus.PREPARING;
      } else {
        nextOrderStatus = OrderStatus.DRIVER_ASSIGNED;
      }
    }

    return { nextGroupStatus, nextOrderStatus };
  }

  private async resolveVendorUserIds(orderId: string): Promise<string[]> {
    const fulfillments = await this.prisma.orderVendorFulfillment.findMany({
      where: { orderId },
      select: { vendorId: true, vendorBranchId: true },
    });
    if (fulfillments.length === 0) return [];
    const orClauses = fulfillments.map((f) => ({
      vendorId: f.vendorId,
      ...(f.vendorBranchId
        ? {
            OR: [
              { role: 'OWNER' as const },
              { branchId: null },
              { branchId: f.vendorBranchId },
            ],
          }
        : {}),
    }));
    const members = await this.prisma.vendorMember.findMany({
      where: { OR: orClauses },
      select: { userId: true },
    });
    return Array.from(new Set(members.map((m) => m.userId)));
  }

  private async commitAcceptanceTransaction(params: {
    dispatchId: string;
    dispatchData: DispatchBroadcastPayload;
    candidate: DispatchCandidateOffer;
    driverId: string;
    order: {
      id: string;
      orderNumber: string;
      type?: OrderType;
      requestedVehicleType?: string | null;
      status: OrderStatus;
      customerId: string;
      distanceKm: unknown;
      customer: { userId: string } | null;
      deliveryGroups: Array<{ id: string; status?: DeliveryGroupStatus }>;
    };
    groupId: string;
    singleVendorId: string | null;
    nextGroupStatus: DeliveryGroupStatus;
    nextOrderStatus: OrderStatus;
    orderDistanceKm: number;
    totalDistanceKm: number;
    pickupLocation?: { lng: number; lat: number } | null;
    dropoffLocation?: { lng: number; lat: number } | null;
    vendorUserIds: string[];
    losingCandidates: DispatchCandidateOffer[];
    acceptScope: string;
  }): Promise<number> {
    const {
      dispatchId,
      dispatchData,
      candidate,
      driverId,
      order,
      groupId,
      singleVendorId,
      nextGroupStatus,
      nextOrderStatus,
      orderDistanceKm,
      totalDistanceKm,
      pickupLocation,
      dropoffLocation,
      vendorUserIds,
      losingCandidates,
      acceptScope,
    } = params;

    let assignedRevision = 0;

    try {
      await this.prisma.$transaction(async (tx) => {
        // Global lock hierarchy: lock orders BEFORE drivers (matching
        // OrdersRepository.cancelOrder and assignDriver) to eliminate AB-BA
        // deadlocks under concurrent accept vs cancel/assign.
        await tx.$queryRaw`SELECT id FROM orders WHERE id = ${order.id} FOR UPDATE`;
        await tx.$queryRaw`SELECT id FROM drivers WHERE id = ${driverId} FOR UPDATE`;

        if (typeof tx.order?.findUnique === 'function') {
          const liveOrder = await tx.order.findUnique({
            where: { id: order.id },
            select: { status: true },
          });
          if (
            liveOrder &&
            (liveOrder.status === OrderStatus.CANCELLED ||
              liveOrder.status === OrderStatus.DELIVERED)
          ) {
            throw new Error(OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED);
          }
        }

        const settings = await this.platformSettings.getSettings();
        const maxActive = settings.maxActiveOrdersPerDriver ?? 1;
        const activeCount = await this.driverWorkload.countActiveUnits(
          tx,
          driverId,
        );
        if (activeCount >= maxActive) {
          throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
        }
        const isStackedOrder = activeCount > 0;
        const effectiveOrderType = order.type ?? dispatchData.type;
        if (isStackedOrder) {
          if (effectiveOrderType === OrderType.RIDE) {
            throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
          }
          if (typeof tx.orderDeliveryGroup?.findFirst === 'function') {
            const activeRideGroup = await tx.orderDeliveryGroup.findFirst({
              where: {
                OR: [
                  { primaryDriverId: driverId },
                  { assistDriverId: driverId },
                ],
                status: {
                  notIn: [
                    DeliveryGroupStatus.CANCELLED,
                    DeliveryGroupStatus.DELIVERED,
                  ],
                },
                order: { type: OrderType.RIDE },
              },
              select: { id: true },
            });
            if (activeRideGroup) {
              throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
            }
          }
          if (
            pickupLocation &&
            dropoffLocation &&
            typeof this.locationRepository?.isDriverWithinBatchCorridor ===
              'function'
          ) {
            const maxVendorMeters =
              Number(settings.batchMaxVendorDistanceKm ?? 2.0) * 1000;
            const maxCustomerMeters =
              Number(settings.batchMaxCustomerDistanceKm ?? 2.5) * 1000;
            const withinCorridor =
              await this.locationRepository.isDriverWithinBatchCorridor(tx, {
                driverId,
                pickupLocation,
                dropoffLocation,
                maxVendorMeters,
                maxCustomerMeters,
                activeOrderStatuses: DRIVER_ACTIVE_ORDER_STATUSES,
              });
            if (!withinCorridor) {
              throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
            }
          }
        }

        let resolvedShiftId = candidate.driverShiftId ?? null;
        if (resolvedShiftId) {
          const shift = await tx.driverShift.findUnique({
            where: { id: resolvedShiftId },
            select: { status: true, driverId: true },
          });
          if (
            !shift ||
            shift.status !== 'ACTIVE' ||
            (shift.driverId && shift.driverId !== driverId)
          ) {
            throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
          }
        }

        const assignedDriver =
          typeof tx.driver?.findUnique === 'function'
            ? await tx.driver.findUnique({
                where: { id: driverId },
                select: {
                  tier: true,
                  vehicleType: true,
                  isApproved: true,
                  deletedAt: true,
                  hasUnpaidCommission: true,
                },
              })
            : null;

        const effectiveRequestedVehicleType =
          order.requestedVehicleType ??
          dispatchData.requestedVehicleType ??
          null;

        if (assignedDriver) {
          if (
            assignedDriver.deletedAt != null ||
            assignedDriver.isApproved === false ||
            assignedDriver.hasUnpaidCommission === true
          ) {
            throw new Error(OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED);
          }

          const vehicleSettings = buildVehicleAvailabilitySettings(settings);
          const effectiveDistanceKm =
            orderDistanceKm > 0
              ? orderDistanceKm
              : Number(order.distanceKm ?? 0);
          if (
            !isDriverVehicleEligibleForOrder({
              orderType: effectiveOrderType,
              requestedVehicleType: effectiveRequestedVehicleType,
              driverVehicleType: assignedDriver.vehicleType,
              orderDistanceKm: effectiveDistanceKm,
              settings: vehicleSettings,
            })
          ) {
            throw new Error(
              effectiveOrderType === OrderType.STANDARD
                ? OrderErrors.STANDARD_ORDER_VEHICLE_NOT_ELIGIBLE
                : OrderErrors.DRIVER_VEHICLE_NOT_ELIGIBLE,
            );
          }
        }

        if (
          !resolvedShiftId &&
          requiresActiveShiftForOrderType(
            settings.driverShiftsEnabled,
            effectiveOrderType,
            assignedDriver?.vehicleType ?? effectiveRequestedVehicleType,
          ) &&
          typeof tx.driverShift?.findFirst === 'function'
        ) {
          const activeShift = await tx.driverShift.findFirst({
            where: { driverId, status: DriverShiftStatus.ACTIVE },
            select: { id: true },
          });
          if (!activeShift) {
            throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
          }
          resolvedShiftId = activeShift.id;
        }

        await tx.orderDispatch.create({
          data: {
            id: dispatchId,
            orderId: order.id,
            driverId,
            driverShiftId: resolvedShiftId,
            deliveryGroupId: groupId,
            type: dispatchData.type,
            distanceKm: candidate.distanceKm,
            estimatedEarnings: candidate.estimatedEarnings,
            status: DispatchStatus.ACCEPTED,
            expiresAt: new Date(dispatchData.expiresAt),
          },
        });

        const groupClaimed = await tx.orderDeliveryGroup.updateMany({
          where: {
            id: groupId,
            primaryDriverId: null,
            status: {
              notIn: [
                DeliveryGroupStatus.CANCELLED,
                DeliveryGroupStatus.DELIVERED,
              ],
            },
          },
          data: {
            primaryDriverId: driverId,
            primaryDriverShiftId: resolvedShiftId,
            ...(assignedDriver?.tier
              ? { primaryDriverTierSnapshot: assignedDriver.tier }
              : {}),
            isStacked: isStackedOrder,
            status: nextGroupStatus,
            assignedByUserId: 'system',
            assignedAt: new Date(),
          },
        });
        if (groupClaimed.count === 0) {
          throw new Error(OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED);
        }

        const shouldAdvanceOrderStatus =
          order.status === OrderStatus.PENDING ||
          order.status === OrderStatus.ACCEPTED ||
          order.status === OrderStatus.LOOKING_FOR_DRIVER ||
          order.status === OrderStatus.PREPARING ||
          order.status === OrderStatus.READY_FOR_PICKUP ||
          nextOrderStatus === OrderStatus.PENDING_PAYMENT;

        const activeGroupCount = order.deliveryGroups.filter(
          (g) => g.status !== DeliveryGroupStatus.CANCELLED,
        ).length;
        const updatedOrder = await tx.order.update({
          where: { id: order.id },
          data: {
            ...(shouldAdvanceOrderStatus && order.status !== nextOrderStatus
              ? { status: nextOrderStatus }
              : {}),
            ...(order.distanceKm == null && activeGroupCount <= 1
              ? { distanceKm: orderDistanceKm }
              : {}),
            revision: { increment: 1 },
          },
          select: { revision: true },
        });
        assignedRevision = updatedOrder.revision;

        await recordOrderStatusEventIdempotent(tx, {
          orderId: order.id,
          deliveryGroupId: groupId,
          eventKey: `dispatch_assigned:${order.id}:${groupId}:${driverId}:${dispatchId}`,
          status: nextOrderStatus,
          note: `Driver assigned to delivery. ${nextOrderStatus === OrderStatus.PENDING_PAYMENT ? 'Awaiting mobile wallet payment.' : ''}`.trim(),
          createdBy: 'system',
          actor: systemActorSnapshot(),
        });

        await this.outbox.record(tx, {
          aggregateType: 'ORDER',
          aggregateId: order.id,
          version: assignedRevision,
          eventType: EVENTS.ORDER_STATUS_CHANGED,
          jobName: EVENT_JOBS.ORDER_STATUS_CHANGED,
          dedupeKey: `notify:order_status:${order.id}:${assignedRevision}`,
          payload: {
            orderId: order.id,
            orderNumber: order.orderNumber,
            oldStatus: order.status,
            newStatus: nextOrderStatus,
            status: nextOrderStatus,
            customerId: order.customerId,
            customerUserId: order.customer?.userId || order.customerId,
            vendorId: singleVendorId,
            vendorUserIds,
            driverId,
            driverUserId: candidate.userId,
            actorUserId: 'system',
            note: 'Driver found and auto-assigned.',
            revision: assignedRevision,
          },
        });

        const assignableStatuses: DriverStatus[] = [
          ...DRIVER_ASSIGNABLE_STATUSES,
        ];
        if (maxActive > 1) {
          assignableStatuses.push(DriverStatus.ON_DELIVERY);
        }
        const flipped = await tx.driver.updateMany({
          where: { id: driverId, status: { in: assignableStatuses } },
          data: { status: DriverStatus.ON_DELIVERY },
        });
        if (flipped.count === 0) {
          throw new Error(OrderErrors.DRIVER_ALREADY_ON_ORDER);
        }

        await this.dispatchRepository.createTerminalRecords(tx, {
          orderId: order.id,
          type: dispatchData.type,
          expiresAt: new Date(dispatchData.expiresAt),
          candidates: losingCandidates,
          status: DispatchStatus.CANCELLED,
        });
      });
    } catch (err) {
      const isP2002 =
        Boolean(err) &&
        typeof err === 'object' &&
        (err as { code?: string }).code === 'P2002';
      // Only release the active broadcast claim if the target order/group is
      // actually terminal (assigned/cancelled). Individual driver failures
      // (e.g., DRIVER_ALREADY_ON_ORDER or vehicle/approval checks) must leave
      // the live broadcast claim intact for the remaining candidates.
      if (
        isP2002 ||
        (err instanceof Error &&
          err.message === OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED)
      ) {
        try {
          if (await this.isTargetTerminal(order.id, groupId)) {
            await this.dispatchRepository.releaseActiveClaim(
              acceptScope,
              dispatchId,
            );
          }
        } catch {
          // best-effort cleanup
        }
      }
      if (isP2002) {
        throw new Error(OrderErrors.ALREADY_ASSIGNED_OR_CANCELLED);
      }
      throw err;
    }

    return assignedRevision;
  }

  private async cleanupAcceptanceRedis(
    dispatchId: string,
    acceptScope: string,
    candidates: DispatchCandidateOffer[],
  ): Promise<void> {
    await this.dispatchRepository.deleteBroadcast(dispatchId);
    const stillOwner = await this.dispatchRepository.releaseActiveClaim(
      acceptScope,
      dispatchId,
    );
    if (stillOwner) {
      await this.dispatchRepository.deleteDispatchState(acceptScope);
    } else {
      this.logger.warn(
        `Dispatch ${dispatchId} accepted but a newer round now owns ${acceptScope}; leaving its claim intact`,
      );
    }

    await this.dispatchRepository.deleteRejectedSet(dispatchId);
    await this.dispatchRepository.removeDispatchForCandidates(
      candidates,
      dispatchId,
    );
    await this.cleanupPendingWavesForScope(acceptScope);
  }

  private async publishAcceptanceTransition(params: {
    order: {
      id: string;
      orderNumber: string;
      status: OrderStatus;
      customerId: string;
      customer: { userId: string } | null;
    };
    singleVendorId: string | null;
    nextStatus: OrderStatus;
    vendorUserIds: string[];
    driverId: string;
    driverUserId: string;
    assignedRevision: number;
  }): Promise<void> {
    const {
      order,
      singleVendorId,
      nextStatus,
      vendorUserIds,
      driverId,
      driverUserId,
      assignedRevision,
    } = params;

    const statusEvent = new OrderStatusChangedEvent(
      order.id,
      order.orderNumber,
      order.status,
      nextStatus,
      order.customerId,
      order.customer?.userId || order.customerId,
      singleVendorId,
      vendorUserIds,
      driverId,
      driverUserId,
      'system',
      'Driver found and auto-assigned.',
      assignedRevision,
    );

    try {
      await Promise.all([
        this.eventsQueue.add(EVENT_JOBS.ORDER_STATUS_CHANGED, statusEvent, {
          jobId: `notify_order_status_${order.id}_${assignedRevision}`,
          attempts: 3,
          backoff: { type: 'exponential', delay: 2_000 },
        }),
        this.workflowDispatcher.onOrderStatusChanged(statusEvent),
      ]);
      await this.outbox.markProcessed('ORDER', order.id, assignedRevision);
    } catch (error: unknown) {
      // Non-fatal: the Outbox row remains unprocessed so OutboxService relays it.
      this.logger.error(
        `Failed post-accept event/workflow publish for ${order.id}: ${error instanceof Error ? error.message : String(error)}`,
      );
    }
  }

  private async triggerEarlyRetryIfAllRejected(
    dispatchId: string,
    orderId: string,
    dispatchData: DispatchBroadcastPayload,
    groupScope: string | null,
  ): Promise<void> {
    const rejectScope = groupScope ?? orderId;
    // Acquire exclusive transition ownership via strict CAS delete BEFORE
    // mutating broadcast/expiry state, preventing concurrent rejections or
    // expiry from both advancing the attempt counter.
    const stillOwner = await this.dispatchRepository.releaseActiveClaim(
      rejectScope,
      dispatchId,
    );
    if (!stillOwner) {
      this.logger.warn(
        `Dispatch ${dispatchId} rejected after another round or handler already released ${rejectScope}; not re-enqueuing`,
      );
      return;
    }

    const rejectedList =
      await this.dispatchRepository.getRejectedDriverIds(dispatchId);

    await this.dispatchRepository.deleteBroadcast(dispatchId);
    await this.dispatchRepository.deleteRejectedSet(dispatchId);
    await this.dispatchRepository.removeDispatchForCandidates(
      dispatchData.candidates || [],
      dispatchId,
    );

    const expiryJob = await this.dispatchQueue.getJob(
      `dispatch-expire-${dispatchId}`,
    );

    if (expiryJob) {
      await expiryJob.remove();

      const settings = await this.platformSettings.getSettings();
      await this.dispatchRepository.saveDispatchState(
        rejectScope,
        {
          attempt: expiryJob.data.attempt + 1,
          excludeDriverIds: expiryJob.data.excludeDriverIds,
        },
        (settings.driverAcceptTimeoutSecs ?? 30) * 60,
      );

      await this.searchTracker?.publishPhase({
        orderId,
        orderNumber: expiryJob.data.orderNumber,
        orderStatus: OrderStatus.LOOKING_FOR_DRIVER,
        phase: DriverSearchPhase.NO_DRIVERS_IN_WAVE,
        attempt: expiryJob.data.attempt + 1,
        maxAttempts: Number(settings.driverSearchMaxAttempts ?? 5),
        contactedCount: 0,
        waveExpiresAt: null,
      });

      await enqueueDispatchWaveSafely(
        this.dispatchQueue,
        {
          orderId,
          orderNumber: expiryJob.data.orderNumber,
          attempt: expiryJob.data.attempt + 1,
          excludeDriverIds: expiryJob.data.excludeDriverIds,
          deliveryGroupId: groupScope,
        },
        {
          jobId: `dispatch-wave-${rejectScope}-${expiryJob.data.attempt + 1}`,
          removeOnComplete: true,
        },
      );
      return;
    }

    const order = await this.prisma.order.findUnique({
      where: { id: orderId },
    });
    if (!order) return;

    const state = await this.dispatchRepository.readDispatchState(rejectScope);
    const nextAttempt = state.attempt + 1;
    const nextExcluded = Array.from(
      new Set([...state.excludeDriverIds, ...rejectedList]),
    );
    const settings = await this.platformSettings.getSettings();
    await this.dispatchRepository.saveDispatchState(
      rejectScope,
      { attempt: nextAttempt, excludeDriverIds: nextExcluded },
      (settings.driverAcceptTimeoutSecs ?? 30) * 60,
    );
    await enqueueDispatchWaveSafely(
      this.dispatchQueue,
      {
        orderId,
        orderNumber: order.orderNumber,
        attempt: nextAttempt,
        excludeDriverIds: nextExcluded,
        deliveryGroupId: groupScope,
      },
      {
        jobId: `dispatch-wave-${rejectScope}-${nextAttempt}`,
        removeOnComplete: true,
      },
    );
  }

  private async cancelDispatchById(
    dispatchId: string,
    orderId: string,
  ): Promise<void> {
    const dispatchData = await this.dispatchRepository.getBroadcast(dispatchId);
    if (!dispatchData) return;

    const scope = dispatchData.deliveryGroupId ?? orderId;
    await this.dispatchRepository.deleteBroadcast(dispatchId);

    if (typeof this.dispatchQueue?.getJob === 'function') {
      const expiryJob = await this.dispatchQueue.getJob(
        `dispatch-expire-${dispatchId}`,
      );
      if (expiryJob) {
        await expiryJob.remove();
      }
    }

    const stillOwner = await this.dispatchRepository.releaseActiveClaim(
      scope,
      dispatchId,
    );
    if (stillOwner) {
      await this.dispatchRepository.deleteDispatchState(scope);
    } else {
      this.logger.warn(
        `Dispatch ${dispatchId} cancelled but ${scope} now owned by another round`,
      );
    }

    const rejectedBy =
      await this.dispatchRepository.getRejectedDriverIds(dispatchId);
    await this.dispatchRepository.deleteRejectedSet(dispatchId);
    await this.dispatchRepository.removeDispatchForCandidates(
      dispatchData.candidates || [],
      dispatchId,
    );

    const unresponded = (dispatchData.candidates || []).filter(
      (c) => !rejectedBy.includes(c.driverId),
    );
    if (unresponded.length > 0) {
      await this.dispatchRepository.createTerminalRecords(this.prisma, {
        orderId,
        type: dispatchData.type,
        expiresAt: new Date(dispatchData.expiresAt),
        candidates: unresponded,
        status: DispatchStatus.CANCELLED,
      });

      for (const candidate of unresponded) {
        this.eventEmitter.emit(
          EVENTS.ORDER_DISPATCH_CANCELLED,
          new OrderDispatchCancelledEvent(
            dispatchId,
            orderId,
            candidate.userId,
          ),
        );
      }
    }

    this.logger.log(
      `Active dispatch ${dispatchId} cancelled for order ${orderId}`,
    );
  }
}
