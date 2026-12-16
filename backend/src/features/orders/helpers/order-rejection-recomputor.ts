import { Injectable, Optional } from '@nestjs/common';
import { DeliveryGroupStatus, OrderStatus, Prisma } from '@prisma/client';
import { PrismaService } from '../../../infrastructure/prisma/prisma.service';
import { PlatformSettingsService } from '../../platform-settings/platform-settings.service';
import { RoutingService } from '../../location/routing.service';
import { haversineKm } from '../../../common/geo/geo.utils';
import { ceilMoneyWholeEgp } from '../../../common/orders/money.helper';
import {
  recordOrderStatusEventIdempotent,
  systemActorSnapshot,
} from './order-actor.helper';

export interface GroupVendorRemovalResult {
  deliveryFeeDelta: number;
  freedDriverIds: string[];
}

interface OrderLocationSnapshot {
  lng: number;
  lat: number;
  zoneId: string | null;
  multiVendorDeliveryDiscountPercent: number | null;
}

/**
 * Computes delivery-group fee adjustments, order totals, proportional discount
 * & tax adjustments, multi-vendor delivery discount recalculation, coin refunds,
 * and prepaid refund obligations when a vendor rejects or times out on an order portion.
 */
@Injectable()
export class OrderRejectionRecomputor {
  constructor(
    private readonly prisma: PrismaService,
    private readonly platformSettings: PlatformSettingsService,
    @Optional() private readonly routingService?: RoutingService,
  ) {}

  private round2(value: number): number {
    return Math.round(value * 100) / 100;
  }

  private async loadOrderLocationSnapshot(
    tx: Prisma.TransactionClient,
    orderId: string,
  ): Promise<OrderLocationSnapshot | null> {
    if (typeof tx.$queryRaw !== 'function') return null;
    const rows = await tx.$queryRaw<
      Array<{
        lng: number | null;
        lat: number | null;
        zoneId: string | null;
        multiVendorDeliveryDiscountPercent?: number | null;
      }>
    >`
      SELECT "zoneId", "multiVendorDeliveryDiscountPercent",
             ST_X("deliveryLocation"::geometry) AS lng,
             ST_Y("deliveryLocation"::geometry) AS lat
      FROM orders WHERE id = ${orderId} AND "deliveryLocation" IS NOT NULL LIMIT 1
    `;
    const row = rows?.[0];
    if (!row || row.lng == null || row.lat == null) return null;
    const rawPct = row.multiVendorDeliveryDiscountPercent;
    return {
      lng: Number(row.lng),
      lat: Number(row.lat),
      zoneId: row.zoneId ?? null,
      multiVendorDeliveryDiscountPercent:
        rawPct != null && Number.isFinite(Number(rawPct))
          ? Number(rawPct)
          : null,
    };
  }

  private async resolveFulfillmentStopRoadDistances(
    tx: Prisma.TransactionClient,
    fulfillments: Array<{
      vendorBranchId?: string | null;
      vendorId?: string | null;
    }>,
    dest: { lng: number; lat: number },
  ): Promise<number[] | null> {
    if (fulfillments.length === 0 || typeof tx.$queryRaw !== 'function') {
      return null;
    }

    const branchIds: string[] = [];
    const missingVendorIds: string[] = [];
    for (const f of fulfillments) {
      if (f.vendorBranchId) {
        branchIds.push(f.vendorBranchId);
      } else if (f.vendorId) {
        missingVendorIds.push(f.vendorId);
      }
    }

    const branchLocs: Array<{ lng: number | null; lat: number | null }> = [];
    if (branchIds.length > 0) {
      const rows = await tx.$queryRaw<
        Array<{ lng: number | null; lat: number | null }>
      >`
        SELECT ST_X(location::geometry) AS lng, ST_Y(location::geometry) AS lat
        FROM vendor_branches WHERE id IN (${Prisma.join(branchIds)}) AND location IS NOT NULL
      `;
      branchLocs.push(...rows);
    }
    if (missingVendorIds.length > 0) {
      const rows = await tx.$queryRaw<
        Array<{ lng: number | null; lat: number | null }>
      >`
        SELECT DISTINCT ON ("vendorId") ST_X(location::geometry) AS lng, ST_Y(location::geometry) AS lat
        FROM vendor_branches WHERE "vendorId" IN (${Prisma.join(missingVendorIds)}) AND location IS NOT NULL
      `;
      branchLocs.push(...rows);
    }

    const validBranches = branchLocs
      .filter(
        (b): b is { lng: number; lat: number } =>
          b.lng != null && b.lat != null,
      )
      .map((b) => ({ lng: Number(b.lng), lat: Number(b.lat) }));

    if (
      validBranches.length === 0 ||
      validBranches.length !== fulfillments.length
    ) {
      return null;
    }

    // Use OSRM road driving distances (matching checkout & store cards), with
    // per-stop Haversine fallback when routing is unavailable or fails.
    if (
      this.routingService &&
      typeof this.routingService.computeRoadDistancesToDestination === 'function'
    ) {
      try {
        const roadResults =
          await this.routingService.computeRoadDistancesToDestination(
            validBranches,
            dest,
          );
        return roadResults.map((r, idx) =>
          Number.isFinite(r.distanceKm) && r.distanceKm >= 0
            ? r.distanceKm
            : haversineKm(validBranches[idx], dest),
        );
      } catch {
        // Fall through to haversine below.
      }
    }

    return validBranches.map((stop) => haversineKm(stop, dest));
  }

  private async computeGroupBreakdown(
    stopDists: number[],
    zoneBaseDeliveryFeeOverride: number | null,
    settings: any,
  ): Promise<{
    rawFee: number;
    finalFee: number;
    discountPercent: number;
    discountAmount: number;
  }> {
    if (
      typeof this.platformSettings.calculateGroupDeliveryFeeBreakdown ===
      'function'
    ) {
      return this.platformSettings.calculateGroupDeliveryFeeBreakdown(
        stopDists,
        zoneBaseDeliveryFeeOverride,
        settings,
        false,
      );
    }

    const finalFee = await this.platformSettings.calculateGroupDeliveryFee(
      stopDists,
      zoneBaseDeliveryFeeOverride,
      settings,
    );
    const pct =
      stopDists.length > 1
        ? Math.max(
            0,
            Math.min(100, Number(settings?.multiVendorDeliveryDiscountPercent ?? 0)),
          )
        : 0;
    const rawFee =
      pct > 0 && pct < 100
        ? Math.max(finalFee, Math.round(finalFee / (1 - pct / 100)))
        : finalFee;
    return {
      rawFee,
      finalFee,
      discountPercent: pct,
      discountAmount: Math.max(0, rawFee - finalFee),
    };
  }

  /**
   * Keep the delivery group coherent after a vendor portion leaves it:
   * - If no portions remain in the group, cancel the group (unless already picked
   *   up / delivered) and cancel its pending dispatches, returning any assigned
   *   drivers so the caller can release them once the tx commits.
   * - Otherwise reduce the group's delivery fee by the extra-vendor surcharge.
   *
   * Returns the change to the ORDER-level delivery fee so the caller can apply
   * it in the single order-level write.
   */
  async syncDeliveryGroupAfterVendorRemoved(
    tx: Prisma.TransactionClient,
    deliveryGroupId: string,
    orderId: string,
    orderStatus: OrderStatus,
  ): Promise<GroupVendorRemovalResult> {
    const group = await tx.orderDeliveryGroup.findUnique({
      where: { id: deliveryGroupId },
      select: {
        deliveryFee: true,
        goldSurchargeAmount: true,
        isPaymentCollector: true,
        sequence: true,
        primaryDriverId: true,
        assistDriverId: true,
      },
    });
    if (!group) return { deliveryFeeDelta: 0, freedDriverIds: [] };

    const remaining = await tx.orderDeliveryGroupItem.count({
      where: { deliveryGroupId },
    });

    if (remaining === 0) {
      // Nobody left to pick up from: cancel the delivery group (as long as it
      // has not been picked up/delivered yet), cancel any pending dispatches for
      // it, and return any assigned driver(s) so they can be freed after commit.
      const carriedGold = Math.max(
        0,
        Math.round(Number((group as { goldSurchargeAmount?: number }).goldSurchargeAmount ?? 0)),
      );
      const wasPaymentCollector = Boolean(
        (group as { isPaymentCollector?: boolean }).isPaymentCollector,
      );
      const cancelled = await tx.orderDeliveryGroup.updateMany({
        where: {
          id: deliveryGroupId,
          status: {
            notIn: [
              DeliveryGroupStatus.CANCELLED,
              DeliveryGroupStatus.PICKED_UP,
              DeliveryGroupStatus.PARTIALLY_PICKED_UP,
              DeliveryGroupStatus.DELIVERED,
            ],
          },
        },
        data: {
          status: DeliveryGroupStatus.CANCELLED,
          deliveryFee: 0,
          ...(carriedGold > 0 ? { goldSurchargeAmount: 0 } : {}),
          ...(wasPaymentCollector ? { isPaymentCollector: false } : {}),
        },
      });
      if (cancelled.count === 0) {
        return { deliveryFeeDelta: 0, freedDriverIds: [] };
      }

      let transferredGold = 0;
      if (
        (carriedGold > 0 || wasPaymentCollector) &&
        typeof tx.orderDeliveryGroup.findFirst === 'function'
      ) {
        const nextActiveGroup = await tx.orderDeliveryGroup.findFirst({
          where: {
            orderId,
            id: { not: deliveryGroupId },
            status: { not: DeliveryGroupStatus.CANCELLED },
          },
          orderBy: { sequence: 'asc' },
          select: { id: true },
        });
        if (nextActiveGroup) {
          await tx.orderDeliveryGroup.update({
            where: { id: nextActiveGroup.id },
            data: {
              ...(carriedGold > 0
                ? {
                    deliveryFee: { increment: carriedGold },
                    goldSurchargeAmount: { increment: carriedGold },
                  }
                : {}),
              ...(wasPaymentCollector ? { isPaymentCollector: true } : {}),
            },
          });
          transferredGold = carriedGold;
        }
      }

      await tx.orderDispatch.updateMany({
        where: { deliveryGroupId, status: 'PENDING' },
        data: { status: 'CANCELLED' },
      });

      if (
        group.primaryDriverId &&
        typeof tx.driverDeliveryIncident?.create === 'function'
      ) {
        await tx.driverDeliveryIncident.create({
          data: {
            orderId,
            deliveryGroupId,
            driverId: group.primaryDriverId,
            incidentType: 'DELIVERY_FAILURE',
            responsibility: 'VENDOR',
            reason: `Delivery ${group.sequence} cancelled — no vendors accepted`,
            reportedByUserId: null,
            occurredAt: new Date(),
          },
        });
      }

      await recordOrderStatusEventIdempotent(tx, {
        orderId,
        deliveryGroupId,
        eventKey: `group_no_vendors:${deliveryGroupId}`,
        status: orderStatus,
        note: `Delivery ${group.sequence} cancelled — no vendors accepted`,
        createdBy: 'system',
        actor: systemActorSnapshot(),
      });
      const freedDriverIds = [
        group.primaryDriverId,
        group.assistDriverId,
      ].filter((id): id is string => Boolean(id));
      return {
        deliveryFeeDelta: -(group.deliveryFee - transferredGold),
        freedDriverIds,
      };
    }

    const preservedGold = Math.max(
      0,
      Math.round(Number((group as { goldSurchargeAmount?: number }).goldSurchargeAmount ?? 0)),
    );
    const currentBaseFee = Math.max(0, group.deliveryFee - preservedGold);

    // Recompute the delivery fee (and road distance) for the remaining vendor portions in this group.
    let newFee: number;
    let newDistanceKm: number | null = null;
    try {
      const remainingItems = await tx.orderDeliveryGroupItem.findMany({
        where: { deliveryGroupId },
        orderBy: { sequence: 'asc' },
        select: { deliveryGroupId: true, fulfillmentId: true, sequence: true },
      });
      if (typeof tx.orderDeliveryGroupItem?.update === 'function') {
        for (let idx = 0; idx < remainingItems.length; idx++) {
          const expectedSeq = idx + 1;
          const row = remainingItems[idx];
          if (
            row.fulfillmentId &&
            typeof row.sequence === 'number' &&
            row.sequence !== expectedSeq
          ) {
            await tx.orderDeliveryGroupItem.update({
              where: {
                deliveryGroupId_fulfillmentId: {
                  deliveryGroupId: row.deliveryGroupId ?? deliveryGroupId,
                  fulfillmentId: row.fulfillmentId,
                },
              },
              data: { sequence: expectedSeq },
            });
          }
        }
      }
      const fulfillmentIds = remainingItems.map((i) => i.fulfillmentId);
      const fulfillments = await tx.orderVendorFulfillment.findMany({
        where: { id: { in: fulfillmentIds } },
        select: { vendorBranchId: true, vendorId: true },
      });

      const orderLoc = await this.loadOrderLocationSnapshot(tx, orderId);
      const settings = await this.platformSettings.getSettings();
      const minFee = Number(settings.minDeliveryFee ?? 15);

      const stopDists = orderLoc
        ? await this.resolveFulfillmentStopRoadDistances(tx, fulfillments, {
            lng: orderLoc.lng,
            lat: orderLoc.lat,
          })
        : null;

      if (orderLoc && stopDists && stopDists.length > 0) {
        newDistanceKm = this.round2(Math.max(...stopDists));

        let zoneBaseDeliveryFeeOverride: number | null = null;
        if (orderLoc.zoneId) {
          const zone = await tx.zone.findUnique({
            where: { id: orderLoc.zoneId },
            select: { baseDeliveryFeeOverride: true },
          });
          zoneBaseDeliveryFeeOverride = zone?.baseDeliveryFeeOverride ?? null;
        }

        const effectiveSettings =
          orderLoc.multiVendorDeliveryDiscountPercent != null
            ? {
                ...settings,
                multiVendorDeliveryDiscountPercent:
                  orderLoc.multiVendorDeliveryDiscountPercent,
              }
            : settings;

        const breakdown = await this.computeGroupBreakdown(
          stopDists,
          zoneBaseDeliveryFeeOverride,
          effectiveSettings,
        );
        newFee = breakdown.finalFee + preservedGold;
      } else {
        // Fallback when coordinates are missing or incomplete: scale base fee proportionally to remaining stops
        newFee =
          Math.max(
            minFee,
            Math.round((currentBaseFee * remaining) / (remaining + 1)),
          ) + preservedGold;
      }
    } catch {
      const minFee = Number(
        (await this.platformSettings.getSettings()).minDeliveryFee ?? 15,
      );
      newFee =
        Math.max(
          minFee,
          Math.round((currentBaseFee * remaining) / (remaining + 1)),
        ) + preservedGold;
    }

    const updateData: Record<string, any> = {};
    if (newFee !== group.deliveryFee) {
      updateData.deliveryFee = newFee;
    }
    if (newDistanceKm != null) {
      updateData.distanceKm = newDistanceKm;
    }
    if (Object.keys(updateData).length === 0) {
      return { deliveryFeeDelta: 0, freedDriverIds: [] };
    }

    await tx.orderDeliveryGroup.update({
      where: { id: deliveryGroupId },
      data: updateData,
    });
    return {
      deliveryFeeDelta: newFee - group.deliveryFee,
      freedDriverIds: [],
    };
  }

  /**
   * Recompute order-level multi-vendor delivery discount (`percent` & `amount`)
   * and `distanceKm` from the surviving active (non-CANCELLED) delivery groups
   * and their remaining vendor stops.
   *
   * Returns `null` only when `tx.orderDeliveryGroup.findMany` is unavailable
   * (e.g. minimal unit-test mocks that don't model delivery groups).
   */
  private async recomputeActiveGroupsDiscountAndDistance(
    tx: Prisma.TransactionClient,
    orderId: string,
    order: {
      zoneId?: string | null;
      multiVendorDeliveryDiscountPercent?: number | null;
    },
    settings: any,
  ): Promise<{
    multiVendorDeliveryDiscountPercent: number;
    multiVendorDeliveryDiscountAmount: number;
    distanceKm?: number;
  } | null> {
    if (typeof tx.orderDeliveryGroup?.findMany !== 'function') {
      return null;
    }

    const activeGroups = await tx.orderDeliveryGroup.findMany({
      where: {
        orderId,
        status: { not: DeliveryGroupStatus.CANCELLED },
      },
      select: {
        id: true,
        deliveryFee: true,
        goldSurchargeAmount: true,
        distanceKm: true,
        items: {
          select: {
            fulfillment: {
              select: {
                id: true,
                status: true,
                vendorId: true,
                vendorBranchId: true,
              },
            },
          },
        },
      },
    });

    if (!Array.isArray(activeGroups) || activeGroups.length === 0) {
      return {
        multiVendorDeliveryDiscountPercent: 0,
        multiVendorDeliveryDiscountAmount: 0,
      };
    }

    let maxDistanceKm = 0;
    const multiStopGroups: Array<{
      deliveryFee: number;
      goldSurchargeAmount: number;
      liveFulfillments: Array<{
        vendorBranchId?: string | null;
        vendorId?: string | null;
      }>;
    }> = [];

    for (const g of activeGroups as Array<any>) {
      const groupDist = Number(g.distanceKm ?? 0);
      if (Number.isFinite(groupDist) && groupDist > maxDistanceKm) {
        maxDistanceKm = groupDist;
      }

      const items = Array.isArray(g.items) ? g.items : [];
      const liveFulfillments = items
        .map((it: any) => it?.fulfillment)
        .filter(
          (f: any) =>
            f && f.status !== 'REJECTED' && f.status !== 'CANCELLED',
        );

      if (liveFulfillments.length >= 2) {
        multiStopGroups.push({
          deliveryFee: Number(g.deliveryFee ?? 0),
          goldSurchargeAmount: Number(g.goldSurchargeAmount ?? 0),
          liveFulfillments,
        });
      }
    }

    // No surviving delivery combines 2+ stores → multi-vendor bundle discount no longer applies.
    if (multiStopGroups.length === 0) {
      return {
        multiVendorDeliveryDiscountPercent: 0,
        multiVendorDeliveryDiscountAmount: 0,
        ...(maxDistanceKm > 0 ? { distanceKm: this.round2(maxDistanceKm) } : {}),
      };
    }

    const rawOrderMvPct = order.multiVendorDeliveryDiscountPercent;
    const effectiveSettings =
      rawOrderMvPct != null && Number.isFinite(Number(rawOrderMvPct))
        ? {
            ...settings,
            multiVendorDeliveryDiscountPercent: Number(rawOrderMvPct),
          }
        : settings;

    let orderLoc: OrderLocationSnapshot | null = null;
    let zoneBaseDeliveryFeeOverride: number | null = null;
    try {
      orderLoc = await this.loadOrderLocationSnapshot(tx, orderId);
      const effectiveZoneId = orderLoc?.zoneId ?? order.zoneId ?? null;
      if (effectiveZoneId && typeof tx.zone?.findUnique === 'function') {
        const zone = await tx.zone.findUnique({
          where: { id: effectiveZoneId },
          select: { baseDeliveryFeeOverride: true },
        });
        zoneBaseDeliveryFeeOverride = zone?.baseDeliveryFeeOverride ?? null;
      }
    } catch {
      orderLoc = null;
    }

    let totalDiscountAmount = 0;
    let appliedDiscountPercent = 0;

    for (const mg of multiStopGroups) {
      let computed = false;
      if (orderLoc) {
        try {
          const stopDists = await this.resolveFulfillmentStopRoadDistances(
            tx,
            mg.liveFulfillments,
            { lng: orderLoc.lng, lat: orderLoc.lat },
          );
          if (stopDists && stopDists.length >= 2) {
            const farthest = Math.max(...stopDists);
            if (farthest > maxDistanceKm) {
              maxDistanceKm = farthest;
            }
            const breakdown = await this.computeGroupBreakdown(
              stopDists,
              zoneBaseDeliveryFeeOverride,
              effectiveSettings,
            );
            totalDiscountAmount += Math.max(0, breakdown.discountAmount);
            if (breakdown.discountPercent > appliedDiscountPercent) {
              appliedDiscountPercent = breakdown.discountPercent;
            }
            computed = true;
          }
        } catch {
          computed = false;
        }
      }

      if (!computed) {
        const pct = Math.max(
          0,
          Math.min(
            100,
            Number(effectiveSettings?.multiVendorDeliveryDiscountPercent ?? 0),
          ),
        );
        if (pct > 0 && pct < 100) {
          const groupBaseFee = Math.max(
            0,
            mg.deliveryFee - Math.max(0, Math.round(mg.goldSurchargeAmount)),
          );
          const inferredRaw = Math.max(
            groupBaseFee,
            Math.round(groupBaseFee / (1 - pct / 100)),
          );
          totalDiscountAmount += Math.max(0, inferredRaw - groupBaseFee);
          if (pct > appliedDiscountPercent) {
            appliedDiscountPercent = pct;
          }
        }
      }
    }

    return {
      multiVendorDeliveryDiscountPercent:
        totalDiscountAmount > 0 ? appliedDiscountPercent : 0,
      multiVendorDeliveryDiscountAmount: totalDiscountAmount,
      ...(maxDistanceKm > 0 ? { distanceKm: this.round2(maxDistanceKm) } : {}),
    };
  }

  /**
   * Reduce order money by the rejected portion.
   *
   * The delivery fee drops only when the delivery itself shrank (a cancelled
   * delivery, or one with fewer vendors riding along) — the caller passes that
   * as `deliveryFeeDelta`. The service fee drops by exactly the rejected
   * vendor's commission, and only when that vendor was uncontracted (contracted
   * vendors' commission is never part of the customer-facing service fee).
   */
  async recomputeTotalsAfterRejection(
    orderId: string,
    rejectedAmount: number,
    deliveryFeeDelta = 0,
    serviceFeeDelta = 0,
    fulfillmentId?: string,
    groupAffected = false,
  ): Promise<void> {
    if (
      rejectedAmount <= 0 &&
      deliveryFeeDelta === 0 &&
      serviceFeeDelta === 0 &&
      !groupAffected
    ) {
      return;
    }

    const settings = await this.platformSettings.getSettings();
    const coinValue = Number(settings.coinValue) || 0;
    const amountSpentPerCoin = Number(settings.amountSpentPerCoin) || 0;

    await this.prisma.$transaction(async (tx) => {
      // Serialize every money mutation for this order (cancel, rejection,
      // payment settlement). Without this a rejection racing a cancellation
      // could each read the pre-change totals and refund the same money twice.
      if (typeof tx.$executeRaw === 'function') {
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('order-money:' || ${orderId}::text))`;
      }

      const order = await tx.order.findUnique({
        where: { id: orderId },
        select: {
          status: true,
          zoneId: true,
          distanceKm: true,
          subtotal: true,
          serviceFee: true,
          tax: true,
          deliveryFee: true,
          multiVendorDeliveryDiscountPercent: true,
          multiVendorDeliveryDiscountAmount: true,
          driverBonusFee: true,
          discount: true,
          coinsUsed: true,
          coinsEarned: true,
          grandTotal: true,
          upfrontAmount: true,
          paymentMethod: true,
          paymentStatus: true,
          customerId: true,
          orderNumber: true,
        },
      });
      if (
        !order ||
        order.status === OrderStatus.CANCELLED ||
        order.status === OrderStatus.DELIVERED
      ) {
        return;
      }

      const customerBonusFee = settings.driverBonusPaidByCustomer
        ? order.driverBonusFee
        : 0;
      const newSubtotal = Math.max(0, order.subtotal - rejectedAmount);
      const newDeliveryFee = Math.max(0, order.deliveryFee + deliveryFeeDelta);
      const newServiceFee = Math.max(0, order.serviceFee + serviceFeeDelta);
      // Tax was charged on (subtotal + serviceFee); re-derive it from the order's
      // own implied rate so the untouched portion keeps its original basis even if
      // the platform rate changed since checkout.
      const taxableBase = order.subtotal + order.serviceFee;
      const impliedTaxRate = taxableBase > 0 ? order.tax / taxableBase : 0;
      const newTax = Math.max(
        0,
        ceilMoneyWholeEgp((newSubtotal + newServiceFee) * impliedTaxRate),
      );

      const oldPreDiscount =
        order.subtotal +
        order.deliveryFee +
        customerBonusFee +
        order.serviceFee +
        order.tax;
      const newPreDiscount =
        newSubtotal +
        newDeliveryFee +
        customerBonusFee +
        newServiceFee +
        newTax;

      // The discount was earned against the original basket, so the part that
      // covered the rejected items must leave with them. Keeping the full
      // discount while shrinking the subtotal would let the customer keep a
      // discount (and the coins paid for it) on food they never received.
      const newDiscount =
        oldPreDiscount > 0
          ? Math.min(
              newPreDiscount,
              Math.round((order.discount * newPreDiscount) / oldPreDiscount),
            )
          : 0;
      const newGrandTotal = Math.max(0, newPreDiscount - newDiscount);
      const newUpfront =
        order.upfrontAmount > 0
          ? Math.min(order.upfrontAmount, newGrandTotal)
          : order.upfrontAmount;
      // Earned coins track the money actually kept, so a rejection also claws
      // back the coins the customer would have earned on the removed items.
      const newCoinsEarned =
        amountSpentPerCoin > 0
          ? Math.floor(newGrandTotal / amountSpentPerCoin)
          : 0;

      // Recompute multi-vendor delivery discount & order distance from surviving
      // active delivery groups so the discount always matches remaining stores.
      const mvRecalc = await this.recomputeActiveGroupsDiscountAndDistance(
        tx,
        orderId,
        order,
        settings,
      );

      const updated = await tx.order.updateMany({
        where: {
          id: orderId,
          status: { notIn: [OrderStatus.CANCELLED, OrderStatus.DELIVERED] },
        },
        data: {
          subtotal: newSubtotal,
          deliveryFee: newDeliveryFee,
          serviceFee: newServiceFee,
          tax: newTax,
          discount: newDiscount,
          coinsEarned: newCoinsEarned,
          grandTotal: newGrandTotal,
          upfrontAmount: newUpfront,
          ...(mvRecalc
            ? {
                multiVendorDeliveryDiscountPercent:
                  mvRecalc.multiVendorDeliveryDiscountPercent,
                multiVendorDeliveryDiscountAmount:
                  mvRecalc.multiVendorDeliveryDiscountAmount,
                ...(mvRecalc.distanceKm != null
                  ? { distanceKm: mvRecalc.distanceKm }
                  : {}),
              }
            : {}),
          revision: { increment: 1 },
        },
      });
      if (updated.count === 0) return;

      // Give back the coins that paid for the discount we just released.
      // `coinsUsed` stays as the historical amount spent; the ledger keeps a
      // single accumulating REFUNDED row per order (unique orderId+type), and
      // a later cancellation only refunds the remainder.
      const discountReleased = order.discount - newDiscount;
      const refundedAgg = await tx.customerCoinTransaction.aggregate({
        where: { orderId, type: 'REFUNDED' },
        _sum: { amount: true },
      });
      const alreadyRefunded = Number(refundedAgg._sum.amount ?? 0);
      const coinsForReleasedDiscount =
        coinValue > 0 ? Math.floor(discountReleased / coinValue) : 0;
      const coinsToRefund = Math.max(
        0,
        Math.min(order.coinsUsed - alreadyRefunded, coinsForReleasedDiscount),
      );

      if (coinsToRefund > 0) {
        await tx.$executeRaw`SELECT id FROM customers WHERE id = ${order.customerId} FOR UPDATE`;
        const customer = await tx.customer.update({
          where: { id: order.customerId },
          data: { coinBalance: { increment: coinsToRefund } },
          select: { coinBalance: true },
        });
        await tx.customerCoinTransaction.upsert({
          where: { orderId_type: { orderId, type: 'REFUNDED' } },
          create: {
            customerId: order.customerId,
            orderId,
            type: 'REFUNDED',
            amount: coinsToRefund,
            balanceAfter: customer.coinBalance,
            description: `Refund for rejected items on order ${order.orderNumber}`,
          },
          update: {
            amount: { increment: coinsToRefund },
            balanceAfter: customer.coinBalance,
          },
        });
      }

      // Record the money movement on the order timeline so finance can audit it.
      const parts: string[] = [];
      if (rejectedAmount > 0) parts.push(`removed ${rejectedAmount} EGP of food`);
      if (deliveryFeeDelta < 0)
        parts.push(`removed ${Math.abs(deliveryFeeDelta)} EGP of delivery fee`);
      else if (deliveryFeeDelta > 0)
        parts.push(`adjusted delivery fee by +${deliveryFeeDelta} EGP`);
      if (parts.length > 0) {
        await recordOrderStatusEventIdempotent(tx, {
          orderId,
          fulfillmentId: fulfillmentId ?? null,
          eventKey: fulfillmentId ? `portion_rejected:${fulfillmentId}` : null,
          status: order.status,
          note: `Vendor portion rejected — ${parts.join(' and ')} on the order`,
          createdBy: 'system',
          actor: systemActorSnapshot(),
        });
      }

      // Prepaid / upfront-paid orders may now owe the customer real money back.
      // There is no dedicated customer cash-wallet model, so any overpayment is
      // written onto the order timeline for finance to settle (notification
      // listener also informs the customer).
      //
      // For COD orders, `paymentStatus` can become COMPLETED once the upfront
      // deposit is confirmed, so only `upfrontAmount - newGrandTotal` (when
      // reduced below the paid deposit) was actually pre-collected.
      if (
        order.paymentStatus === 'PAID' ||
        order.paymentStatus === 'COMPLETED'
      ) {
        const alreadyPaidCash =
          order.paymentMethod === 'CASH_ON_DELIVERY'
            ? order.upfrontAmount
            : order.grandTotal;
        const cashRefundOwed = Math.max(0, alreadyPaidCash - newGrandTotal);
        if (cashRefundOwed > 0) {
          await recordOrderStatusEventIdempotent(tx, {
            orderId,
            fulfillmentId: fulfillmentId ?? null,
            eventKey: fulfillmentId
              ? `refund_obligation:${fulfillmentId}`
              : null,
            status: order.status,
            note: `Refund obligation: ${cashRefundOwed} EGP owed to customer after portion rejection (payment already ${order.paymentStatus})`,
            createdBy: 'system',
            actor: systemActorSnapshot(),
          });
        }
      }
    });
  }
}
