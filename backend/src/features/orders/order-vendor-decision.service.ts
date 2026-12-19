import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import {
  DeliveryGroupStatus,
  OrderStatus,
  OrderVendorFulfillmentStatus,
  PaymentMethod,
  Prisma,
  VendorMemberRole,
} from '@prisma/client';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { OrdersRepository } from './orders.repository';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import {
  CartErrors,
  OrderErrors,
  ProductErrors,
} from '../../common/constants/response.constants';
import { EVENTS } from '../../common/events/event-names';
import {
  OrderFulfillmentDecidedEvent,
  OrderItemsModifiedEvent,
  OrderStatusChangedEvent,
  OrderVendorRejectedEvent,
} from '../../common/events';
import { JwtAccessPayload } from '../../common/interfaces/jwt-payload.interface';
import { StockService, StockLineItem } from './helpers/stock.service';
import { OrderAuthorizationHelper } from './helpers/order-authorization.helper';
import { OrderRejectionRecomputor } from './helpers/order-rejection-recomputor';
import { RoutingService } from '../location/routing.service';
import { ceilMoneyWholeEgp } from '../../common/orders/money.helper';
import { OrderCancellationService } from './transitions/order-cancellation.service';
import {
  recordOrderStatusEventIdempotent,
  resolveOrderActorSnapshot,
  sanitizeCancelReason,
  systemActorSnapshot,
} from './helpers/order-actor.helper';
import { FulfillmentTransitionService } from './transitions/fulfillment-transition.service';
import { DeliveryGroupTransitionService } from './transitions/delivery-group-transition.service';
import {
  AddVendorOrderItemDto,
  EditVendorOrderItemsDto,
} from './dto/vendor-decision.dto';
import { ConversationsService } from '../chat/conversations.service';
import { MessagesService } from '../chat/messages.service';

export interface RejectFulfillmentDto {
  /** Machine-readable reason code (enum on the client, stable for analytics). */
  code: string;
  reason: string;
  reasonAr?: string;
}

/**
 * Per-vendor decisions on a customer order.
 *
 * Each vendor accepts or rejects only its own `OrderVendorFulfillment`; other
 * vendors' portions are never touched. Rejection never deletes rows: the items
 * are stamped `rejectedAt` (auditable) and the customer's money is reduced by
 * the rejected portion, per the agreed "refund the rejected portion" rule.
 */
@Injectable()
export class OrderVendorDecisionService {
  private readonly logger = new Logger(OrderVendorDecisionService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly ordersRepository: OrdersRepository,
    private readonly cancellationService: OrderCancellationService,
    private readonly platformSettings: PlatformSettingsService,
    private readonly eventEmitter: EventEmitter2,
    @Optional()
    private readonly fulfillmentTransitions?: FulfillmentTransitionService,
    @Optional()
    private readonly deliveryGroupTransitions?: DeliveryGroupTransitionService,
    @Optional() private readonly stockService?: StockService,
    @Optional() private readonly authHelper?: OrderAuthorizationHelper,
    @Optional() private readonly rejectionRecomputor?: OrderRejectionRecomputor,
    @Optional() private readonly routingService?: RoutingService,
    @Optional() private readonly conversationsService?: ConversationsService,
    @Optional() private readonly messagesService?: MessagesService,
  ) {}

  private get stock(): StockService {
    return this.stockService ?? new StockService();
  }

  private get auth(): OrderAuthorizationHelper {
    return this.authHelper ?? new OrderAuthorizationHelper(this.prisma);
  }

  private get recomputor(): OrderRejectionRecomputor {
    return (
      this.rejectionRecomputor ??
      new OrderRejectionRecomputor(
        this.prisma,
        this.platformSettings,
        this.routingService,
      )
    );
  }

  // ─── Vendor workflow ───────────────────────────────────────────────────────

  async accept(actor: JwtAccessPayload, fulfillmentId: string) {
    const fulfillment = await this.assertVendorMember(actor, fulfillmentId);

    const order = await this.prisma.order.findUnique({
      where: { id: fulfillment.orderId },
      select: { status: true },
    });
    if (
      !order ||
      order.status === OrderStatus.CANCELLED ||
      order.status === OrderStatus.DELIVERED
    ) {
      throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
    }

    if (fulfillment.status !== OrderVendorFulfillmentStatus.PENDING) {
      throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
    }

    const claimed = await this.prisma.orderVendorFulfillment.updateMany({
      where: {
        id: fulfillmentId,
        status: OrderVendorFulfillmentStatus.PENDING,
      },
      data: {
        status: OrderVendorFulfillmentStatus.ACCEPTED,
        decidedByUserId: actor.sub,
        decidedAt: new Date(),
        rejectionCode: null,
        rejectionReason: null,
        rejectionReasonAr: null,
      },
    });
    if (claimed.count === 0) {
      throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
    }

    this.logger.log(
      `Fulfillment ${fulfillmentId} for order ${fulfillment.orderId} ACCEPTED by ${actor.sub}`,
    );

    await this.maybeAdvanceToDispatch(fulfillment.orderId);
    await this.emitDecided(
      fulfillment,
      OrderVendorFulfillmentStatus.ACCEPTED,
      actor.sub,
    );
    return this.findById(fulfillmentId);
  }

  /**
   * Reject only this vendor's portion:
   *  - stamp the vendor portion REJECTED with an auditable reason;
   *  - stamp its items `rejectedAt` (never delete — audit trail + original
   *    price snapshot must survive);
   *  - restore their stock like a cancellation does;
   *  - never dispatch them;
   *  - reduce the customer's totals by the rejected portion and emit a single
   *    customer notification naming the vendor, items and reason.
   */
  async reject(
    actor: JwtAccessPayload | null,
    fulfillmentId: string,
    dto: RejectFulfillmentDto,
  ) {
    const actorSub = actor?.sub ?? 'system';
    const fulfillment = await this.assertVendorMember(actor, fulfillmentId);

    const rejectableStatuses: OrderVendorFulfillmentStatus[] = [
      OrderVendorFulfillmentStatus.PENDING,
      OrderVendorFulfillmentStatus.ACCEPTED,
      OrderVendorFulfillmentStatus.PREPARING,
      OrderVendorFulfillmentStatus.READY_FOR_PICKUP,
    ];
    if (
      !rejectableStatuses.includes(fulfillment.status) ||
      fulfillment.pickedUpAt != null
    ) {
      throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
    }

    const reason = dto.reason?.trim();
    if (!reason) {
      throw new BadRequestException(OrderErrors.REJECTION_REASON_REQUIRED);
    }

    const order = await this.prisma.order.findUnique({
      where: { id: fulfillment.orderId },
      select: {
        id: true,
        orderNumber: true,
        customerId: true,
        customer: { select: { userId: true } },
        status: true,
        paymentMethod: true,
        paymentStatus: true,
      },
    });
    if (!order) throw new NotFoundException(OrderErrors.NOT_FOUND);
    if (
      order.status === OrderStatus.CANCELLED ||
      order.status === OrderStatus.DELIVERED
    ) {
      throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
    }

    const items = await this.prisma.orderItem.findMany({
      where: { fulfillmentId, rejectedAt: null },
      select: {
        id: true,
        productId: true,
        variantId: true,
        variantName: true,
        quantity: true,
        selectedUnit: true,
        totalPrice: true,
        productName: true,
        product: {
          select: {
            hasVariants: true,
            tracksStock: true,
            sellByStrip: true,
            stripsPerPackage: true,
          },
        },
        variant: { select: { tracksStock: true } },
      },
    });

    const refundAmount = items.reduce((sum, i) => sum + i.totalPrice, 0);

    // The customer pays commission as a service fee only for UNCONTRACTED
    // vendors, so rejecting a contracted vendor must not reduce it.
    let isContracted: boolean;
    if (
      (fulfillment as { isContracted?: boolean | null }).isContracted != null
    ) {
      isContracted = Boolean(
        (fulfillment as { isContracted?: boolean | null }).isContracted,
      );
    } else {
      const [rejectedVendor, rejectedBranch] = await Promise.all([
        this.prisma.vendor.findUnique({
          where: { id: fulfillment.vendorId },
          select: { isContracted: true },
        }),
        fulfillment.vendorBranchId
          ? this.prisma.vendorBranch.findUnique({
              where: { id: fulfillment.vendorBranchId },
              select: { isContracted: true },
            })
          : Promise.resolve(null),
      ]);
      isContracted =
        rejectedBranch?.isContracted != null
          ? rejectedBranch.isContracted
          : (rejectedVendor?.isContracted ?? false);
    }
    const serviceFeeDelta = isContracted
      ? 0
      : -ceilMoneyWholeEgp(refundAmount * (fulfillment.commissionRate / 100));

    const result = await this.prisma.$transaction(async (tx) => {
      const claimed = await tx.orderVendorFulfillment.updateMany({
        where: {
          id: fulfillmentId,
          status: { in: rejectableStatuses },
          pickedUpAt: null,
        },
        data: {
          status: OrderVendorFulfillmentStatus.REJECTED,
          decidedByUserId: actorSub,
          decidedAt: new Date(),
          rejectionCode: dto.code,
          rejectionReason: reason,
          rejectionReasonAr: dto.reasonAr?.trim() || null,
        },
      });
      if (claimed.count === 0) {
        throw new BadRequestException(OrderErrors.FULFILLMENT_ALREADY_DECIDED);
      }

      // Auditable: keep the rows, mark them rejected.
      await tx.orderItem.updateMany({
        where: { fulfillmentId, rejectedAt: null },
        data: { rejectedAt: new Date() },
      });

      // Which delivery was this portion riding on, before it is removed?
      const ridingGroup = await tx.orderDeliveryGroupItem.findFirst({
        where: { fulfillmentId },
        select: { deliveryGroupId: true },
      });

      // Pull them out of any delivery group so they can never be dispatched.
      await tx.orderDeliveryGroupItem.deleteMany({
        where: { fulfillmentId },
      });

      // Losing a vendor can cancel its whole delivery (nobody left to pick up
      // from) or dynamically recompute the delivery fee for remaining vendor stops.
      const groupSync = ridingGroup
        ? await this.recomputor.syncDeliveryGroupAfterVendorRemoved(
            tx,
            ridingGroup.deliveryGroupId,
            fulfillment.orderId,
            order.status,
          )
        : { deliveryFeeDelta: 0, freedDriverIds: [] as string[] };

      await this.stock.restoreForItems(tx, items);

      return {
        items,
        refundAmount,
        deliveryFeeDelta: groupSync.deliveryFeeDelta,
        freedDriverIds: groupSync.freedDriverIds,
        ridingGroupId: ridingGroup?.deliveryGroupId ?? null,
      };
    });

    await Promise.all(
      Array.from(new Set(result.freedDriverIds)).map((driverId) =>
        this.ordersRepository.freeDriver(driverId),
      ),
    );

    // Recompute the money under the order-money advisory lock so a concurrent
    // cancellation or second rejection cannot double-refund the same portion.
    await this.recomputor.recomputeTotalsAfterRejection(
      fulfillment.orderId,
      refundAmount,
      result.deliveryFeeDelta,
      serviceFeeDelta,
      fulfillmentId,
      Boolean(result.ridingGroupId),
    );

    this.logger.log(
      `Fulfillment ${fulfillmentId} for order ${fulfillment.orderId} REJECTED by ${actorSub} (${dto.code})`,
    );

    const allRejected = await this.recomputeOrderStatus(fulfillment.orderId);

    if (allRejected) {
      // Every vendor said no → reuse the existing cancellation/refund workflow
      // (coins refunded, stock restored, dispatch cancelled) rather than
      // leaving an invalid active order behind. Guard against two simultaneous
      // rejections/timeouts both entering `cancelOrder` at the same time.
      const cancelReason =
        sanitizeCancelReason(reason) ?? 'All vendors rejected their portions';
      try {
        await this.cancellationService.cancelOrder(
          actor,
          fulfillment.orderId,
          cancelReason,
          { vendorId: fulfillment.vendorId },
        );
      } catch (err) {
        const latest = await this.prisma.order.findUnique({
          where: { id: fulfillment.orderId },
          select: { status: true },
        });
        if (latest?.status !== OrderStatus.CANCELLED) {
          throw err;
        }
      }
    } else {
      // A rejected portion can be the last thing keeping its delivery from
      // being ready (a sibling portion was already declared ready, and this
      // one just left the group). Re-check before dispatch handoff: otherwise
      // the delivery stays DRIVER_ASSIGNED and its driver can never pass the
      // "ready for pickup" gate.
      if (result.ridingGroupId && this.fulfillmentTransitions) {
        await this.fulfillmentTransitions.syncGroupReadinessAfterPortionRemoved(
          fulfillment.orderId,
          result.ridingGroupId,
          actorSub,
        );
      }
      // A portion may have been rejected while others are already accepted and
      // none are still pending — start the driver search in that case.
      await this.maybeAdvanceToDispatch(fulfillment.orderId);
      // If a cancelled delivery group left all surviving groups already delivered,
      // advance the aggregate order to DELIVERED so settlement runs.
      if (this.deliveryGroupTransitions) {
        await this.deliveryGroupTransitions.recomputeGroupedOrderStatusAfterCancel(
          fulfillment.orderId,
        );
      }
    }

    const vendor = await this.prisma.vendor.findUnique({
      where: { id: fulfillment.vendorId },
      select: {
        storeName: true,
        storeNameAr: true,
        members: {
          where: { role: VendorMemberRole.OWNER },
          select: { userId: true },
        },
      },
    });

    await this.emitDecided(
      fulfillment,
      OrderVendorFulfillmentStatus.REJECTED,
      actorSub,
    );

    this.eventEmitter.emit(
      EVENTS.ORDER_VENDOR_REJECTED,
      new OrderVendorRejectedEvent(
        fulfillment.orderId,
        order.orderNumber,
        order.customerId,
        order.customer.userId,
        fulfillmentId,
        fulfillment.vendorId,
        vendor?.storeName ?? '',
        vendor?.storeNameAr ?? null,
        dto.code,
        reason,
        dto.reasonAr?.trim() || null,
        result.items.map((i) => i.productName),
        refundAmount,
        allRejected,
        actorSub,
      ),
    );

    return this.findById(fulfillmentId);
  }

  /**
   * Edit items within a single vendor fulfillment before pickup:
   *  - update existing item quantities (adjusting stock delta);
   *  - remove unavailable items (stamped `rejectedAt`, stock restored);
   *  - replace/substitute unavailable items with catalog or custom items;
   *  - add new catalog or custom items (stock decremented);
   *  - recompute fulfillment subtotal and order subtotal/serviceFee/tax/discount/grandTotal/coins/upfront
   *    under the order-money advisory lock;
   *  - emit real-time update + customer notification and optionally post a summary in the order chat.
   */
  async editFulfillmentItems(
    actor: JwtAccessPayload,
    fulfillmentId: string,
    dto: EditVendorOrderItemsDto,
  ) {
    const fulfillment = await this.assertVendorMember(actor, fulfillmentId);

    const editableStatuses: OrderVendorFulfillmentStatus[] = [
      OrderVendorFulfillmentStatus.PENDING,
      OrderVendorFulfillmentStatus.ACCEPTED,
      OrderVendorFulfillmentStatus.PREPARING,
      OrderVendorFulfillmentStatus.READY_FOR_PICKUP,
    ];
    if (
      !editableStatuses.includes(fulfillment.status) ||
      fulfillment.pickedUpAt != null
    ) {
      throw new BadRequestException(OrderErrors.ORDER_ITEMS_NOT_EDITABLE);
    }

    const updateItems = dto.updateItems ?? [];
    const removeItemIds = Array.from(new Set(dto.removeItemIds ?? []));
    const replaceItems = dto.replaceItems ?? [];
    const addItems = dto.addItems ?? [];

    if (
      updateItems.length === 0 &&
      removeItemIds.length === 0 &&
      replaceItems.length === 0 &&
      addItems.length === 0
    ) {
      throw new BadRequestException(OrderErrors.NO_ITEM_CHANGES_SPECIFIED);
    }

    // Prevent conflicting operations on the same OrderItem ID.
    const touchedIds = new Set<string>();
    const registerTouched = (id: string) => {
      if (touchedIds.has(id)) {
        throw new BadRequestException(OrderErrors.INVALID_AMOUNT);
      }
      touchedIds.add(id);
    };
    for (const u of updateItems) registerTouched(u.orderItemId);
    for (const rId of removeItemIds) registerTouched(rId);
    for (const rep of replaceItems) registerTouched(rep.orderItemId);

    const resolveNewItemSpec = async (spec: AddVendorOrderItemDto) => {
      const qty = Math.round(Number(spec.quantity ?? 1));
      if (!Number.isInteger(qty) || qty < 1 || qty > 99) {
        throw new BadRequestException(OrderErrors.INVALID_AMOUNT);
      }
      const selectedUnit = spec.selectedUnit ?? 'package';

      if (!spec.productId) {
        if (spec.variantId || (spec.optionIds && spec.optionIds.length > 0)) {
          throw new BadRequestException(CartErrors.INVALID_OPTION);
        }
        const customName = spec.customName?.trim() ?? '';
        const customPrice = spec.customPrice;
        if (
          !customName ||
          customPrice == null ||
          !Number.isInteger(customPrice) ||
          customPrice < 0
        ) {
          throw new BadRequestException(OrderErrors.INVALID_AMOUNT);
        }
        return {
          productId: null as string | null,
          variantId: null as string | null,
          productName: customName,
          variantName: null as string | null,
          baseUnitPrice: customPrice,
          unitPrice: customPrice,
          quantity: qty,
          totalPrice: customPrice * qty,
          selectedUnit: 'package',
          specialRequest: spec.specialRequest?.trim() || null,
          options: [] as Array<{
            optionId: string;
            optionName: string;
            groupName: string | null;
            priceAdded: number;
          }>,
          stockItem: null as StockLineItem | null,
        };
      }

      const product = await this.prisma.product.findFirst({
        where: {
          id: spec.productId,
          vendorId: fulfillment.vendorId,
          isActive: true,
          deletedAt: null,
        },
        include: {
          variants: {
            where: { isActive: true },
            include: {
              optionGroups: {
                include: { options: { where: { isActive: true } } },
              },
            },
          },
          optionGroups: {
            include: { options: { where: { isActive: true } } },
          },
          offers: {
            where: { isActive: true },
          },
        },
      });
      if (!product) {
        throw new NotFoundException(ProductErrors.NOT_FOUND);
      }

      let selectedVariant: (typeof product.variants)[number] | null = null;
      if (spec.variantId) {
        selectedVariant =
          product.variants.find((v) => v.id === spec.variantId) ?? null;
        if (!selectedVariant) {
          throw new NotFoundException(ProductErrors.VARIANT_NOT_FOUND);
        }
      } else if (product.hasVariants) {
        throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
      }

      if (
        selectedUnit === 'strip' &&
        (!product.sellByStrip || Number(product.stripsPerPackage ?? 0) < 2)
      ) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }

      const uniqueOptionIds = Array.from(new Set(spec.optionIds ?? []));
      const allGroups = [
        ...(product.optionGroups ?? []),
        ...(selectedVariant?.optionGroups ?? []),
      ];
      const optionById = new Map<
        string,
        { id: string; name: string; priceAdded: number; groupId: string; groupName: string }
      >();
      for (const g of allGroups) {
        for (const o of g.options) {
          optionById.set(o.id, {
            id: o.id,
            name: o.name,
            priceAdded: Math.round(Number(o.priceAdded ?? 0)),
            groupId: g.id,
            groupName: g.name,
          });
        }
      }

      const picksByGroup = new Map<string, number>();
      for (const g of allGroups) picksByGroup.set(g.id, 0);
      for (const optId of uniqueOptionIds) {
        const found = optionById.get(optId);
        if (!found) {
          throw new BadRequestException(CartErrors.INVALID_OPTION);
        }
        picksByGroup.set(
          found.groupId,
          (picksByGroup.get(found.groupId) ?? 0) + 1,
        );
      }
      for (const g of allGroups) {
        const count = picksByGroup.get(g.id) ?? 0;
        const minimum = g.isRequired ? Math.max(1, g.minSelect) : g.minSelect;
        if (count < minimum) {
          throw new BadRequestException(CartErrors.REQUIRED_OPTION_MISSING);
        }
        if (count > g.maxSelect) {
          throw new BadRequestException(CartErrors.TOO_MANY_OPTIONS);
        }
      }

      // Resolve canonical price from active offers / variant / basePrice unless explicitly overridden
      const now = new Date();
      const activeOffers = (product.offers ?? []).filter((o) => {
        if (!o.isActive) return false;
        if (o.startDate && new Date(o.startDate) > now) return false;
        if (o.endDate && new Date(o.endDate) < now) return false;
        return true;
      });
      const productActiveOffer = activeOffers.find((o) => !o.variantId);
      const discountRatio =
        productActiveOffer &&
        productActiveOffer.originalPrice &&
        Number(productActiveOffer.originalPrice) >
          Number(productActiveOffer.offerPrice)
          ? (Number(productActiveOffer.originalPrice) -
              Number(productActiveOffer.offerPrice)) /
            Number(productActiveOffer.originalPrice)
          : 0;

      let resolvedBasePrice = 0;
      if (spec.customPrice != null) {
        resolvedBasePrice = Math.round(spec.customPrice);
      } else if (selectedVariant) {
        const vBase = Number(selectedVariant.basePrice ?? 0);
        const variantOffer = activeOffers.find(
          (o) => o.variantId === selectedVariant!.id,
        );
        if (variantOffer) {
          resolvedBasePrice = Number(variantOffer.offerPrice);
        } else if (discountRatio > 0) {
          resolvedBasePrice = Math.max(
            0,
            Math.round(vBase * (1 - discountRatio)),
          );
        } else {
          resolvedBasePrice = vBase;
        }
      } else if (productActiveOffer) {
        resolvedBasePrice = Number(productActiveOffer.offerPrice);
      } else {
        resolvedBasePrice = Number(product.basePrice ?? 0);
      }

      const applyStripDivision =
        selectedUnit === 'strip' &&
        spec.customPrice == null &&
        product.sellByStrip === true &&
        Number(product.stripsPerPackage ?? 0) >= 2;
      const baseUnitPrice = applyStripDivision
        ? Math.max(
            1,
            Math.ceil(resolvedBasePrice / Number(product.stripsPerPackage)),
          )
        : Math.round(resolvedBasePrice);

      const resolvedOptions = uniqueOptionIds.map((optId) => {
        const found = optionById.get(optId)!;
        return {
          optionId: found.id,
          optionName: found.name,
          groupName: found.groupName,
          priceAdded: found.priceAdded,
        };
      });
      const optionsTotal = resolvedOptions.reduce(
        (sum, o) => sum + o.priceAdded,
        0,
      );
      const unitPrice = baseUnitPrice + optionsTotal;

      return {
        productId: product.id,
        variantId: selectedVariant?.id ?? null,
        productName: product.name,
        variantName: selectedVariant?.name ?? null,
        baseUnitPrice,
        unitPrice,
        quantity: qty,
        totalPrice: unitPrice * qty,
        selectedUnit,
        specialRequest: spec.specialRequest?.trim() || null,
        options: resolvedOptions,
        stockItem: {
          productId: product.id,
          variantId: selectedVariant?.id ?? null,
          variantName: selectedVariant?.name ?? null,
          quantity: qty,
          selectedUnit,
          product: {
            hasVariants: product.hasVariants,
            tracksStock: product.tracksStock,
            sellByStrip: product.sellByStrip,
            stripsPerPackage: product.stripsPerPackage,
          },
          variant: selectedVariant
            ? { tracksStock: selectedVariant.tracksStock }
            : null,
        } as StockLineItem,
      };
    };

    const resolvedAdds = await Promise.all(addItems.map(resolveNewItemSpec));
    const resolvedReplaces = await Promise.all(
      replaceItems.map(async (rep) => ({
        orderItemId: rep.orderItemId,
        replacement: await resolveNewItemSpec(rep.replacement),
      })),
    );

    const settings = await this.platformSettings.getSettings();
    const coinValue = Number(settings.coinValue) || 0;
    const amountSpentPerCoin = Number(settings.amountSpentPerCoin) || 0;
    const actorSnapshot = await resolveOrderActorSnapshot(
      this.prisma,
      actor.sub,
      { orderId: fulfillment.orderId, fulfillmentId },
    );

    let isContracted: boolean;
    if (
      (fulfillment as { isContracted?: boolean | null }).isContracted != null
    ) {
      isContracted = Boolean(
        (fulfillment as { isContracted?: boolean | null }).isContracted,
      );
    } else {
      const [vendorRow, branchRow] = await Promise.all([
        this.prisma.vendor.findUnique({
          where: { id: fulfillment.vendorId },
          select: { isContracted: true },
        }),
        fulfillment.vendorBranchId
          ? this.prisma.vendorBranch.findUnique({
              where: { id: fulfillment.vendorBranchId },
              select: { isContracted: true },
            })
          : Promise.resolve(null),
      ]);
      isContracted =
        branchRow?.isContracted != null
          ? branchRow.isContracted
          : (vendorRow?.isContracted ?? false);
    }

    const txResult = await this.prisma.$transaction(async (tx) => {
      if (typeof tx.$executeRaw === 'function') {
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('order-money:' || ${fulfillment.orderId}::text))`;
      }

      const freshFulfillment = await tx.orderVendorFulfillment.findUnique({
        where: { id: fulfillmentId },
        select: {
          id: true,
          orderId: true,
          vendorId: true,
          vendorBranchId: true,
          status: true,
          pickedUpAt: true,
          subtotal: true,
          commissionRate: true,
        },
      });
      if (
        !freshFulfillment ||
        !editableStatuses.includes(freshFulfillment.status) ||
        freshFulfillment.pickedUpAt != null
      ) {
        throw new BadRequestException(OrderErrors.ORDER_ITEMS_NOT_EDITABLE);
      }

      const order = await tx.order.findUnique({
        where: { id: freshFulfillment.orderId },
        select: {
          id: true,
          orderNumber: true,
          status: true,
          customerId: true,
          customer: { select: { userId: true } },
          subtotal: true,
          deliveryFee: true,
          driverBonusFee: true,
          serviceFee: true,
          tax: true,
          discount: true,
          coinsUsed: true,
          coinsEarned: true,
          grandTotal: true,
          upfrontAmount: true,
          paymentMethod: true,
          paymentStatus: true,
          revision: true,
          deliveryGroups: {
            where: { status: { not: DeliveryGroupStatus.CANCELLED } },
            select: {
              primaryDriver: { select: { userId: true } },
              assistDriver: { select: { userId: true } },
            },
          },
          _count: { select: { vendorFulfillments: true } },
        },
      });
      if (!order) throw new NotFoundException(OrderErrors.NOT_FOUND);

      const nonEditableOrderStatuses: OrderStatus[] = [
        OrderStatus.PICKED_UP,
        OrderStatus.DELIVERED,
        OrderStatus.CANCELLED,
      ];
      if (nonEditableOrderStatuses.includes(order.status)) {
        throw new BadRequestException(OrderErrors.ORDER_ITEMS_NOT_EDITABLE);
      }

      // Load active items belonging to this fulfillment (also support legacy
      // single-vendor rows where fulfillmentId may be null).
      const isSingleFulfillmentOrder =
        (order._count?.vendorFulfillments ?? 1) <= 1;
      const existingItems = await tx.orderItem.findMany({
        where: isSingleFulfillmentOrder
          ? {
              orderId: order.id,
              rejectedAt: null,
              OR: [{ fulfillmentId }, { fulfillmentId: null }],
            }
          : { fulfillmentId, rejectedAt: null },
        include: {
          product: {
            select: {
              hasVariants: true,
              tracksStock: true,
              sellByStrip: true,
              stripsPerPackage: true,
            },
          },
          variant: { select: { tracksStock: true } },
        },
      });

      const itemById = new Map(existingItems.map((i) => [i.id, i]));
      for (const id of touchedIds) {
        if (!itemById.has(id)) {
          throw new NotFoundException(OrderErrors.ORDER_ITEM_NOT_FOUND);
        }
      }

      const oldFulfillmentSubtotal = existingItems.reduce(
        (sum, i) => sum + i.totalPrice,
        0,
      );

      // Compute surviving active item count before committing mutations.
      const survivingCount =
        existingItems.length -
        removeItemIds.length -
        resolvedReplaces.length +
        resolvedReplaces.length +
        resolvedAdds.length;
      if (survivingCount <= 0) {
        throw new BadRequestException(
          OrderErrors.CANNOT_REMOVE_ALL_ORDER_ITEMS,
        );
      }

      const stockToRestore: StockLineItem[] = [];
      const stockToDecrement: StockLineItem[] = [];
      const changesEn: string[] = [];
      const changesAr: string[] = [];
      let newFulfillmentSubtotal = oldFulfillmentSubtotal;
      const now = new Date();

      // 1. Quantity updates
      for (const u of updateItems) {
        const existing = itemById.get(u.orderItemId)!;
        if (u.quantity === existing.quantity) continue;

        const diffQty = u.quantity - existing.quantity;
        const newLineTotal = existing.unitPrice * u.quantity;
        newFulfillmentSubtotal += newLineTotal - existing.totalPrice;

        if (diffQty > 0) {
          stockToDecrement.push({
            productId: existing.productId,
            variantId: existing.variantId,
            variantName: existing.variantName,
            quantity: diffQty,
            selectedUnit: existing.selectedUnit,
            product: existing.product,
            variant: existing.variant,
          });
        } else {
          stockToRestore.push({
            productId: existing.productId,
            variantId: existing.variantId,
            variantName: existing.variantName,
            quantity: Math.abs(diffQty),
            selectedUnit: existing.selectedUnit,
            product: existing.product,
            variant: existing.variant,
          });
        }

        await tx.orderItem.update({
          where: { id: existing.id },
          data: {
            quantity: u.quantity,
            totalPrice: newLineTotal,
          },
        });

        const label = existing.variantName
          ? `${existing.productName} (${existing.variantName})`
          : existing.productName;
        changesEn.push(`${label}: qty ${existing.quantity} → ${u.quantity}`);
        changesAr.push(
          `تعديل كمية ${label} من ${existing.quantity} إلى ${u.quantity}`,
        );
      }

      // 2. Removals (auditable soft-reject)
      for (const rId of removeItemIds) {
        const existing = itemById.get(rId)!;
        newFulfillmentSubtotal -= existing.totalPrice;
        stockToRestore.push({
          productId: existing.productId,
          variantId: existing.variantId,
          variantName: existing.variantName,
          quantity: existing.quantity,
          selectedUnit: existing.selectedUnit,
          product: existing.product,
          variant: existing.variant,
        });

        await tx.orderItem.update({
          where: { id: existing.id },
          data: { rejectedAt: now },
        });

        const label = existing.variantName
          ? `${existing.productName} (${existing.variantName})`
          : existing.productName;
        changesEn.push(`Removed ${label}`);
        changesAr.push(`حذف ${label}`);
      }

      // 3. Replacements (mark old unavailable + add substitute)
      for (const rep of resolvedReplaces) {
        const oldItem = itemById.get(rep.orderItemId)!;
        const sub = rep.replacement;
        newFulfillmentSubtotal += sub.totalPrice - oldItem.totalPrice;

        stockToRestore.push({
          productId: oldItem.productId,
          variantId: oldItem.variantId,
          variantName: oldItem.variantName,
          quantity: oldItem.quantity,
          selectedUnit: oldItem.selectedUnit,
          product: oldItem.product,
          variant: oldItem.variant,
        });
        if (sub.stockItem) {
          stockToDecrement.push(sub.stockItem);
        }

        await tx.orderItem.update({
          where: { id: oldItem.id },
          data: { rejectedAt: now },
        });

        await tx.orderItem.create({
          data: {
            orderId: order.id,
            fulfillmentId,
            productId: sub.productId,
            variantId: sub.variantId,
            productName: sub.productName,
            variantName: sub.variantName,
            baseUnitPrice: sub.baseUnitPrice,
            unitPrice: sub.unitPrice,
            quantity: sub.quantity,
            totalPrice: sub.totalPrice,
            selectedUnit: sub.selectedUnit,
            specialRequest: sub.specialRequest,
            selectedOptions:
              sub.options.length > 0
                ? {
                    create: sub.options.map((o) => ({
                      optionId: o.optionId,
                      optionName: o.optionName,
                      groupName: o.groupName,
                      priceAdded: o.priceAdded,
                    })),
                  }
                : undefined,
          },
        });

        const oldLabel = oldItem.variantName
          ? `${oldItem.productName} (${oldItem.variantName})`
          : oldItem.productName;
        const newLabel = sub.variantName
          ? `${sub.productName} (${sub.variantName})`
          : sub.productName;
        changesEn.push(`Replaced ${oldLabel} with ${newLabel} ×${sub.quantity}`);
        changesAr.push(
          `استبدال ${oldLabel} بـ ${newLabel} (×${sub.quantity})`,
        );
      }

      // 4. Additions
      for (const add of resolvedAdds) {
        newFulfillmentSubtotal += add.totalPrice;
        if (add.stockItem) {
          stockToDecrement.push(add.stockItem);
        }

        await tx.orderItem.create({
          data: {
            orderId: order.id,
            fulfillmentId,
            productId: add.productId,
            variantId: add.variantId,
            productName: add.productName,
            variantName: add.variantName,
            baseUnitPrice: add.baseUnitPrice,
            unitPrice: add.unitPrice,
            quantity: add.quantity,
            totalPrice: add.totalPrice,
            selectedUnit: add.selectedUnit,
            specialRequest: add.specialRequest,
            selectedOptions:
              add.options.length > 0
                ? {
                    create: add.options.map((o) => ({
                      optionId: o.optionId,
                      optionName: o.optionName,
                      groupName: o.groupName,
                      priceAdded: o.priceAdded,
                    })),
                  }
                : undefined,
          },
        });

        const addLabel = add.variantName
          ? `${add.productName} (${add.variantName})`
          : add.productName;
        changesEn.push(`Added ${addLabel} ×${add.quantity}`);
        changesAr.push(`إضافة ${addLabel} (×${add.quantity})`);
      }

      if (changesEn.length === 0) {
        throw new BadRequestException(OrderErrors.NO_ITEM_CHANGES_SPECIFIED);
      }

      newFulfillmentSubtotal = Math.max(0, Math.round(newFulfillmentSubtotal));
      const subtotalDelta = newFulfillmentSubtotal - oldFulfillmentSubtotal;

      // Apply stock changes atomically (restore first so same-SKU swaps succeed cleanly).
      if (stockToRestore.length > 0) {
        await this.stock.restoreForItems(tx, stockToRestore);
      }
      if (stockToDecrement.length > 0) {
        await this.stock.decrementForItems(tx, stockToDecrement);
      }

      // Compute updated order financials
      const customerBonusFee = settings.driverBonusPaidByCustomer
        ? order.driverBonusFee
        : 0;
      const newOrderSubtotal = Math.max(0, order.subtotal + subtotalDelta);
      const oldPortionServiceFee = isContracted
        ? 0
        : ceilMoneyWholeEgp(
            oldFulfillmentSubtotal * (freshFulfillment.commissionRate / 100),
          );
      const newPortionServiceFee = isContracted
        ? 0
        : ceilMoneyWholeEgp(
            newFulfillmentSubtotal * (freshFulfillment.commissionRate / 100),
          );
      const serviceFeeDelta = newPortionServiceFee - oldPortionServiceFee;
      const newServiceFee = Math.max(0, order.serviceFee + serviceFeeDelta);

      const taxableBase = order.subtotal + order.serviceFee;
      const configuredTaxRate = Number(settings.defaultTaxRate ?? 0) / 100;
      const effectiveTaxRate =
        order.tax <= 0
          ? 0
          : configuredTaxRate > 0
            ? configuredTaxRate
            : taxableBase > 0
              ? order.tax / taxableBase
              : 0;
      const newTax = Math.max(
        0,
        ceilMoneyWholeEgp((newOrderSubtotal + newServiceFee) * effectiveTaxRate),
      );

      const oldPreDiscount =
        order.subtotal +
        order.deliveryFee +
        customerBonusFee +
        order.serviceFee +
        order.tax;
      const newPreDiscount =
        newOrderSubtotal +
        order.deliveryFee +
        customerBonusFee +
        newServiceFee +
        newTax;

      // Shrink discount proportionally if basket shrank; never increase discount.
      const newDiscount =
        newPreDiscount < oldPreDiscount && oldPreDiscount > 0
          ? Math.min(
              newPreDiscount,
              Math.round((order.discount * newPreDiscount) / oldPreDiscount),
            )
          : Math.min(newPreDiscount, order.discount);

      const newGrandTotal = Math.max(0, newPreDiscount - newDiscount);

      // Guard: cannot increase the customer's total on an already-paid non-COD order.
      const isPrepaidPaid =
        order.paymentMethod !== PaymentMethod.CASH_ON_DELIVERY &&
        (order.paymentStatus === 'PAID' || order.paymentStatus === 'COMPLETED');
      if (isPrepaidPaid && newGrandTotal > order.grandTotal) {
        throw new BadRequestException(
          OrderErrors.CANNOT_INCREASE_PREPAID_ORDER_TOTAL,
        );
      }

      const newUpfront =
        order.upfrontAmount > 0
          ? Math.min(order.upfrontAmount, newGrandTotal)
          : order.upfrontAmount;
      const newCoinsEarned =
        amountSpentPerCoin > 0
          ? Math.floor(newGrandTotal / amountSpentPerCoin)
          : 0;

      await tx.orderVendorFulfillment.update({
        where: { id: fulfillmentId },
        data: { subtotal: newFulfillmentSubtotal },
      });

      const updatedOrder = await tx.order.update({
        where: { id: order.id },
        data: {
          subtotal: newOrderSubtotal,
          serviceFee: newServiceFee,
          tax: newTax,
          discount: newDiscount,
          coinsEarned: newCoinsEarned,
          grandTotal: newGrandTotal,
          upfrontAmount: newUpfront,
          revision: { increment: 1 },
        },
        select: { revision: true },
      });

      // Refund released coins if discount shrank.
      const discountReleased = Math.max(0, order.discount - newDiscount);
      if (discountReleased > 0 && coinValue > 0 && order.coinsUsed > 0) {
        const refundedAgg = await tx.customerCoinTransaction.aggregate({
          where: { orderId: order.id, type: 'REFUNDED' },
          _sum: { amount: true },
        });
        const alreadyRefunded = Number(refundedAgg._sum.amount ?? 0);
        const coinsForReleasedDiscount = Math.floor(
          discountReleased / coinValue,
        );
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
            where: { orderId_type: { orderId: order.id, type: 'REFUNDED' } },
            create: {
              customerId: order.customerId,
              orderId: order.id,
              type: 'REFUNDED',
              amount: coinsToRefund,
              balanceAfter: customer.coinBalance,
              description: `Refund for modified items on order ${order.orderNumber}`,
            },
            update: {
              amount: { increment: coinsToRefund },
              balanceAfter: customer.coinBalance,
            },
          });
        }
      }

      const summaryEn = changesEn.join('; ');
      const summaryAr = changesAr.join('، ');
      const trimmedNote = dto.note?.trim() || null;

      await recordOrderStatusEventIdempotent(tx, {
        orderId: order.id,
        fulfillmentId,
        eventKey: `items_edited:${fulfillmentId}:rev:${updatedOrder.revision}`,
        status: order.status,
        note: `Order items edited (${order.grandTotal} → ${newGrandTotal} EGP): ${summaryEn}${trimmedNote ? ` — Note: ${trimmedNote}` : ''}`,
        createdBy: actor.sub,
        actor: actorSnapshot,
      });

      // Record refund obligation if prepaid cash now exceeds newGrandTotal.
      if (
        order.paymentStatus === 'PAID' ||
        order.paymentStatus === 'COMPLETED'
      ) {
        const alreadyPaidCash =
          order.paymentMethod === PaymentMethod.CASH_ON_DELIVERY
            ? order.upfrontAmount
            : order.grandTotal;
        const cashRefundOwed = Math.max(0, alreadyPaidCash - newGrandTotal);
        if (cashRefundOwed > 0) {
          await recordOrderStatusEventIdempotent(tx, {
            orderId: order.id,
            fulfillmentId,
            eventKey: `refund_obligation:edit:${fulfillmentId}:rev:${updatedOrder.revision}`,
            status: order.status,
            note: `Refund obligation: ${cashRefundOwed} EGP owed to customer after item modification (payment already ${order.paymentStatus})`,
            createdBy: 'system',
            actor: systemActorSnapshot(),
          });
        }
      }

      const driverUserIds: string[] = Array.from(
        new Set(
          (order.deliveryGroups ?? [])
            .flatMap((g) => [
              g?.primaryDriver?.userId,
              g?.assistDriver?.userId,
            ])
            .filter((id): id is string => Boolean(id)),
        ),
      );

      return {
        orderId: order.id,
        orderNumber: order.orderNumber,
        customerId: order.customerId,
        customerUserId: order.customer.userId,
        orderStatus: order.status,
        fulfillmentStatus: freshFulfillment.status,
        oldGrandTotal: order.grandTotal,
        newGrandTotal,
        revision: updatedOrder.revision,
        summaryEn,
        summaryAr,
        changesAr,
        changesEn,
        note: trimmedNote,
        driverUserIds,
      };
    });

    const [vendor, vendorUserIds] = await Promise.all([
      this.prisma.vendor.findUnique({
        where: { id: fulfillment.vendorId },
        select: { storeName: true, storeNameAr: true },
      }),
      this.ordersRepository.getVendorUserIds(
        fulfillment.vendorId,
        fulfillment.vendorBranchId,
      ),
    ]);

    // Post an auditable system notice in the order chat if requested (default true)
    if (
      dto.notifyInChat !== false &&
      this.conversationsService &&
      this.messagesService
    ) {
      try {
        const conv =
          await this.conversationsService.createSystemOrderConversation(
            txResult.orderId,
          );
        if (conv?.id) {
          const storeLabel = vendor?.storeNameAr || vendor?.storeName || 'المتجر';
          const lines = [
            `تحديث على أصناف الطلب #${txResult.orderNumber} من ${storeLabel}:`,
            ...txResult.changesAr.map((c) => `• ${c}`),
          ];
          if (txResult.oldGrandTotal !== txResult.newGrandTotal) {
            lines.push(
              `الإجمالي: ${txResult.oldGrandTotal} ج.م ← ${txResult.newGrandTotal} ج.م`,
            );
          }
          if (txResult.note) {
            lines.push(`ملاحظة المتجر: ${txResult.note}`);
          }
          await this.messagesService.sendSystemMessage(
            conv.id,
            lines.join('\n'),
            {
              kind: 'ORDER_ITEMS_MODIFIED',
              orderId: txResult.orderId,
              fulfillmentId,
              oldGrandTotal: txResult.oldGrandTotal,
              newGrandTotal: txResult.newGrandTotal,
              changesAr: txResult.changesAr,
              changesEn: txResult.changesEn,
              note: txResult.note,
            },
          );
        }
      } catch (err) {
        this.logger.warn(
          `Failed to post item-modification notice to order chat for ${txResult.orderId}: ${err instanceof Error ? err.message : String(err)}`,
        );
      }
    }

    this.eventEmitter.emit(
      EVENTS.ORDER_ITEMS_MODIFIED,
      new OrderItemsModifiedEvent(
        txResult.orderId,
        txResult.orderNumber,
        txResult.customerId,
        txResult.customerUserId,
        fulfillmentId,
        fulfillment.vendorId,
        vendor?.storeName ?? '',
        vendor?.storeNameAr ?? null,
        vendorUserIds,
        txResult.driverUserIds,
        txResult.orderStatus,
        txResult.fulfillmentStatus,
        txResult.oldGrandTotal,
        txResult.newGrandTotal,
        txResult.summaryEn,
        txResult.summaryAr,
        txResult.note,
        actor.sub,
        txResult.revision,
      ),
    );

    return this.ordersRepository.findById(txResult.orderId);
  }

  // ─── Queries ───────────────────────────────────────────────────────────────

  /**
   * Portions this vendor still has to answer, across every vendor the caller
   * is a member of. The vendor set is resolved from membership, never from a
   * client-supplied id.
   */
  async listPendingForVendor(actor: JwtAccessPayload) {
    if (
      actor &&
      (actor.role === 'SUPER_ADMIN' ||
        actor.role === 'ADMIN' ||
        (await this.auth.canManageOrders(actor.sub, actor.role)))
    ) {
      return this.prisma.orderVendorFulfillment.findMany({
        where: {
          status: OrderVendorFulfillmentStatus.PENDING,
          order: {
            status: { notIn: [OrderStatus.CANCELLED, OrderStatus.DELIVERED] },
          },
        },
        orderBy: { createdAt: 'desc' },
        include: this.fulfillmentInclude(),
      });
    }

    const memberships = await this.prisma.vendorMember.findMany({
      where: { userId: actor.sub },
      select: { vendorId: true, branchId: true, role: true },
    });
    if (memberships.length === 0) {
      throw new ForbiddenException(OrderErrors.NOT_MEMBER_OF_VENDOR);
    }

    const membershipConditions: Prisma.OrderVendorFulfillmentWhereInput[] =
      memberships.map((m) => ({
        vendorId: m.vendorId,
        ...(m.role !== VendorMemberRole.OWNER && m.branchId
          ? { OR: [{ vendorBranchId: m.branchId }, { vendorBranchId: null }] }
          : {}),
      }));
    return this.prisma.orderVendorFulfillment.findMany({
      where: {
        OR: membershipConditions,
        status: OrderVendorFulfillmentStatus.PENDING,
        order: {
          status: { notIn: [OrderStatus.CANCELLED, OrderStatus.DELIVERED] },
        },
      },
      orderBy: { createdAt: 'desc' },
      include: this.fulfillmentInclude(),
    });
  }

  async listForVendor(actor: JwtAccessPayload, vendorId: string) {
    if (
      actor &&
      (actor.role === 'SUPER_ADMIN' ||
        actor.role === 'ADMIN' ||
        (await this.auth.canManageOrders(actor.sub, actor.role)))
    ) {
      return this.prisma.orderVendorFulfillment.findMany({
        where: { vendorId },
        orderBy: { createdAt: 'desc' },
        include: this.fulfillmentInclude(),
      });
    }

    const member = await this.prisma.vendorMember.findUnique({
      where: { vendorId_userId: { vendorId, userId: actor.sub } },
      select: { id: true, branchId: true, role: true },
    });
    if (!member) {
      throw new ForbiddenException(OrderErrors.NOT_MEMBER_OF_VENDOR);
    }

    const effectiveBranchId =
      member.role === VendorMemberRole.OWNER ? null : member.branchId;

    return this.prisma.orderVendorFulfillment.findMany({
      where: {
        vendorId,
        ...(effectiveBranchId
          ? {
              OR: [
                { vendorBranchId: effectiveBranchId },
                { vendorBranchId: null },
              ],
            }
          : {}),
      },
      orderBy: { createdAt: 'desc' },
      include: this.fulfillmentInclude(),
    });
  }

  async listForOrder(orderId: string) {
    return this.prisma.orderVendorFulfillment.findMany({
      where: { orderId },
      orderBy: { createdAt: 'asc' },
      include: this.fulfillmentInclude(),
    });
  }

  async findById(fulfillmentId: string) {
    const row = await this.prisma.orderVendorFulfillment.findUnique({
      where: { id: fulfillmentId },
      include: this.fulfillmentInclude(),
    });
    if (!row) {
      throw new NotFoundException(OrderErrors.FULFILLMENT_NOT_FOUND);
    }
    return row;
  }

  // ─── Internals ─────────────────────────────────────────────────────────────

  private async assertVendorMember(
    actor: JwtAccessPayload | null,
    fulfillmentId: string,
  ) {
    const fulfillment = await this.prisma.orderVendorFulfillment.findUnique({
      where: { id: fulfillmentId },
      select: {
        id: true,
        orderId: true,
        vendorId: true,
        vendorBranchId: true,
        status: true,
        pickedUpAt: true,
        subtotal: true,
        commissionRate: true,
        isContracted: true,
      },
    });
    if (!fulfillment) {
      throw new NotFoundException(OrderErrors.FULFILLMENT_NOT_FOUND);
    }

    // Vendor identity is derived from the fulfillment itself, never from a
    // client-supplied vendorId, so a member cannot act on another vendor or branch.
    if (actor && actor.role !== 'ADMIN' && actor.role !== 'SUPER_ADMIN') {
      const canManage = await this.auth.canManageOrders(actor.sub, actor.role);
      if (!canManage) {
        const member = await this.prisma.vendorMember.findUnique({
          where: {
            vendorId_userId: {
              vendorId: fulfillment.vendorId,
              userId: actor.sub,
            },
          },
          select: { id: true, branchId: true, role: true },
        });
        if (!member) {
          throw new ForbiddenException(OrderErrors.NOT_MEMBER_OF_VENDOR);
        }
        if (
          member.role !== VendorMemberRole.OWNER &&
          member.branchId &&
          fulfillment.vendorBranchId &&
          member.branchId !== fulfillment.vendorBranchId
        ) {
          throw new ForbiddenException(OrderErrors.NOT_ASSIGNED_TO_BRANCH);
        }
      }
    }
    return fulfillment;
  }

  private fulfillmentInclude() {
    return {
      items: {
        where: { rejectedAt: null },
        select: {
          id: true,
          fulfillmentId: true,
          productId: true,
          productName: true,
          variantName: true,
          quantity: true,
          selectedUnit: true,
          unitPrice: true,
          totalPrice: true,
          specialRequest: true,
          selectedOptions: true,
          product: { select: { imageUrl: true } },
        },
      },
      vendor: {
        select: {
          id: true,
          storeName: true,
          storeNameAr: true,
          logo: true,
          coverImage: true,
          isContracted: true,
          commissionRate: true,
          phone: true,
        },
      },
      vendorBranch: {
        select: {
          id: true,
          name: true,
          nameAr: true,
          address: true,
          phone: true,
          isContracted: true,
          commissionRate: true,
        },
      },
      groups: {
        select: {
          deliveryGroup: {
            select: {
              id: true,
              sequence: true,
              status: true,
              primaryDriverId: true,
              assistDriverId: true,
            },
          },
        },
      },
    };
  }

  private async emitDecided(
    fulfillment: {
      id: string;
      orderId: string;
      vendorId: string;
      vendorBranchId?: string | null;
    },
    status: OrderVendorFulfillmentStatus,
    actorUserId: string,
  ): Promise<void> {
    const [order, vendorUserIds] = await Promise.all([
      this.prisma.order.findUnique({
        where: { id: fulfillment.orderId },
        select: {
          orderNumber: true,
          status: true,
          revision: true,
          customerId: true,
          customer: { select: { userId: true } },
          deliveryGroups: {
            where: { status: { not: DeliveryGroupStatus.CANCELLED } },
            select: {
              primaryDriver: { select: { userId: true } },
              assistDriver: { select: { userId: true } },
            },
          },
          _count: {
            select: { vendorFulfillments: true },
          },
        },
      }),
      this.ordersRepository.getVendorUserIds(
        fulfillment.vendorId,
        fulfillment.vendorBranchId,
      ),
    ]);
    if (!order) return;

    const driverUserIds: string[] = Array.from(
      new Set(
        ((order as any).deliveryGroups ?? [])
          .flatMap((g: any) => [
            g?.primaryDriver?.userId as string | undefined,
            g?.assistDriver?.userId as string | undefined,
          ])
          .filter((id: string | undefined): id is string => Boolean(id)),
      ),
    );

    const totalFulfillments = (
      order as { _count?: { vendorFulfillments?: number } }
    )._count?.vendorFulfillments;

    this.eventEmitter.emit(
      EVENTS.ORDER_FULFILLMENT_DECIDED,
      new OrderFulfillmentDecidedEvent(
        fulfillment.orderId,
        order.orderNumber,
        order.customerId,
        order.customer.userId,
        fulfillment.id,
        fulfillment.vendorId,
        vendorUserIds,
        status,
        actorUserId,
        driverUserIds,
        order.status,
        order.revision,
        totalFulfillments,
      ),
    );
  }

  /**
   * Recompute the customer-facing order status from its portions.
   * Returns true when every portion is rejected/cancelled (→ cancel the order).
   */
  private async recomputeOrderStatus(orderId: string): Promise<boolean> {
    const portions = await this.prisma.orderVendorFulfillment.findMany({
      where: { orderId },
      select: { status: true },
    });
    if (portions.length === 0) return false;

    const allDead = portions.every(
      (p) =>
        p.status === OrderVendorFulfillmentStatus.REJECTED ||
        p.status === OrderVendorFulfillmentStatus.CANCELLED,
    );
    if (allDead) return true;

    // Some portion is still awaiting a vendor decision. Only walk the order back to
    // PENDING while it is still in a pre-fulfilment state — never resurrect an
    // order that is already being prepared, dispatched or delivered, because
    // that would strand the vendors/drivers that already committed.
    const anyPending = portions.some(
      (p) => p.status === OrderVendorFulfillmentStatus.PENDING,
    );
    const REOPENABLE: OrderStatus[] = [
      OrderStatus.PENDING,
      OrderStatus.ACCEPTED,
      OrderStatus.PREPARING,
      OrderStatus.LOOKING_FOR_DRIVER,
    ];
    const order = await this.prisma.order.findUnique({
      where: { id: orderId },
      select: { status: true },
    });
    if (anyPending && order && REOPENABLE.includes(order.status)) {
      try {
        await this.ordersRepository.updateStatus(
          orderId,
          'PENDING',
          'system',
          undefined,
          undefined,
          order.status,
        );
      } catch {
        // Concurrent transition already moved the order atomically.
      }
    }
    return false;
  }

  /**
   * Once every vendor portion has been answered (none left PENDING) and at
   * least one was accepted, move the ORDER into the driver-search state so the
   * dispatch handoff runs. A multi-vendor order is then dispatched one round
   * per delivery group by the handoff, so this only flips the order status once.
   *
   * Guarded and best-effort: a concurrent decision that already advanced the
   * order makes this a no-op rather than an error.
   */
  private async maybeAdvanceToDispatch(orderId: string): Promise<void> {
    const portions = await this.prisma.orderVendorFulfillment.findMany({
      where: { orderId },
      select: { status: true },
    });
    if (portions.length === 0) return;

    const anyPending = portions.some(
      (p) => p.status === OrderVendorFulfillmentStatus.PENDING,
    );
    const anyAccepted = portions.some(
      (p) =>
        p.status === OrderVendorFulfillmentStatus.ACCEPTED ||
        p.status === OrderVendorFulfillmentStatus.PREPARING ||
        p.status === OrderVendorFulfillmentStatus.READY_FOR_PICKUP,
    );
    if (anyPending || !anyAccepted) return;

    const order = await this.prisma.order.findUnique({
      where: { id: orderId },
      select: {
        status: true,
        customer: { select: { userId: true } },
      },
    });
    if (!order) return;

    const advanceable: OrderStatus[] = [
      OrderStatus.PENDING,
      OrderStatus.ACCEPTED,
      OrderStatus.PREPARING,
    ];
    if (!advanceable.includes(order.status)) return;

    try {
      await this.prisma.orderDeliveryGroup.updateMany({
        where: {
          orderId,
          primaryDriverId: null,
          status: {
            in: [DeliveryGroupStatus.PENDING, DeliveryGroupStatus.ACCEPTED],
          },
        },
        data: { status: DeliveryGroupStatus.LOOKING_FOR_DRIVER },
      });

      const updated = await this.ordersRepository.updateStatus(
        orderId,
        OrderStatus.LOOKING_FOR_DRIVER,
        'system',
        'All vendor portions decided — searching for drivers',
        undefined,
        order.status,
      );

      const vendorIds = Array.from(
        new Set(
          (
            ((updated as any).vendorFulfillments ?? []) as Array<{
              vendorId: string;
            }>
          ).map((f) => f.vendorId),
        ),
      );
      const singleVendorId = vendorIds.length === 1 ? vendorIds[0] : null;
      const groups = ((updated as any).deliveryGroups ?? []) as Array<{
        primaryDriverId?: string | null;
        primaryDriver?: { userId?: string | null } | null;
        isPaymentCollector?: boolean;
        status?: string;
      }>;
      const collectorGroup =
        groups.find((g) => g.isPaymentCollector && g.primaryDriverId) ??
        groups.find((g) => g.primaryDriverId && g.status !== 'CANCELLED') ??
        null;

      const vendorUserIds = await this.ordersRepository.getOrderVendorUserIds(
        orderId,
        null,
      );

      this.eventEmitter.emit(
        EVENTS.ORDER_STATUS_CHANGED,
        new OrderStatusChangedEvent(
          updated.id,
          updated.orderNumber,
          order.status,
          OrderStatus.LOOKING_FOR_DRIVER,
          updated.customerId,
          order.customer.userId,
          singleVendorId,
          vendorUserIds,
          collectorGroup?.primaryDriverId ?? null,
          collectorGroup?.primaryDriver?.userId ?? null,
          'system',
          'All vendor portions decided — searching for drivers',
          updated.revision,
        ),
      );
    } catch {
      // Lost a race with another decision or flow that already advanced it.
    }
  }
}
