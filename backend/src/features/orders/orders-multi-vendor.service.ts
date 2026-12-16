import { OutboxService } from '../../infrastructure/outbox/outbox.service';
import { EVENT_JOBS } from '../../infrastructure/queue/queues.constants';
import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { randomUUID } from 'crypto';
import { OrderStatus } from '@prisma/client';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { CartService } from '../cart/cart.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import { PlaceOrderDto } from './dto/order.dto';
import {
  OrdersRepository,
  OrderItemData,
  redeemChatOfferMessagesInTx,
} from './orders.repository';
import { StockService } from './helpers/stock.service';
import { runOrderTxWithRetry } from './helpers/order-tx-retry.helper';
import { OrderActivePolicyHelper } from './helpers/order-active-policy.helper';
import {
  applyOrderCoinsAndUpfront,
  resolveActiveDriverBonusFee,
  resolveGoldSurchargeAmount,
} from './helpers/order-pricing.helper';
import { ceilMoneyWholeEgp } from '../../common/orders/money.helper';
import { BranchAllocatorHelper } from './helpers/branch-allocator.helper';
import { RoutingService } from '../location/routing.service';
import {
  OrderGroupingService,
  VendorStop,
  GroupingResult,
  haversineKm,
} from './order-grouping.service';
import { CustomerErrors } from '../../common/constants/response.constants';
import { OrderErrors } from '../../common/constants/response.constants';
import { JwtAccessPayload } from '../../common/interfaces/jwt-payload.interface';
import { EVENTS } from '../../common/events/event-names';
import { OrderCreatedEvent } from '../../common/events';
import {
  recordOrderStatusEventIdempotent,
  resolveOrderActorSnapshot,
} from './helpers/order-actor.helper';

export interface PlaceMultiVendorOrderDto {
  /** 2+ vendors; a single vendor should use the existing POST /orders. */
  vendorIds: string[];
  paymentMethod: string;
  deliveryAddress: string;
  deliveryLocation: [number, number];
  specialRequest?: string;
  coinsToUse?: number;
}

/**
 * Multi-vendor checkout.
 *
 * One customer checkout → exactly ONE `Order` (one charge, one idempotency
 * key) plus:
 *   - one `OrderVendorFulfillment` per vendor (independently fulfillable), and
 *   - one `OrderDeliveryGroup` per planned route (each may have its own driver).
 *
 * Single-vendor / custom-delivery / ride behaviour is untouched: those still go
 * through OrdersCheckoutService.
 */
@Injectable()
export class OrdersMultiVendorService {
  private readonly logger = new Logger(OrdersMultiVendorService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly cartService: CartService,
    private readonly platformSettings: PlatformSettingsService,
    private readonly activePolicyOrMock: OrderActivePolicyHelper,
    private readonly ordersRepository: OrdersRepository,
    private readonly grouping: OrderGroupingService,
    private readonly eventEmitter: EventEmitter2,
    private readonly outbox: OutboxService,
    @Optional() private readonly stockService?: StockService,
    @Optional() private readonly branchAllocatorHelper?: BranchAllocatorHelper,
    @Optional() private readonly routingService?: RoutingService,
  ) {}

  private get stock(): StockService {
    return this.stockService ?? new StockService();
  }

  private get activePolicy(): OrderActivePolicyHelper {
    if (
      this.activePolicyOrMock &&
      typeof (this.activePolicyOrMock as any).validateActiveOrderLimit ===
        'function'
    ) {
      return this.activePolicyOrMock;
    }
    return new OrderActivePolicyHelper(this.prisma, this.platformSettings);
  }

  private get branchAllocator(): BranchAllocatorHelper {
    return (
      this.branchAllocatorHelper ??
      new BranchAllocatorHelper(this.ordersRepository, this.cartService)
    );
  }

  // ─── Fee estimate ─────────────────────────────────────────────────────────

  /**
   * Price a multi-vendor checkout without writing anything, so the customer
   * sees the real per-delivery breakdown before committing.
   */
  async estimate(actor: JwtAccessPayload, dto: PlaceMultiVendorOrderDto) {
    const vendorIds = this.normaliseVendorIds(dto.vendorIds);
    const plan = await this.buildPlan(actor, vendorIds, dto);
    return this.formatEstimate(plan);
  }

  /**
   * Price a single-vendor order whose items span 2+ open branches.
   */
  async estimateSingleVendorMultiBranch(
    actor: JwtAccessPayload,
    dto: PlaceOrderDto,
  ) {
    const plan = await this.buildPlan(
      actor,
      [dto.vendorId],
      this.toMultiVendorDto(dto),
    );
    return this.formatEstimate(plan);
  }

  private formatEstimate(
    plan: Awaited<ReturnType<OrdersMultiVendorService['buildPlan']>>,
  ) {
    const uniqueVendorCount = new Set(plan.portions.map((p) => p.vendorId))
      .size;
    const distanceKm = this.round2(
      Math.max(0, ...plan.grouping.groups.map((g) => g.farthestToCustomerKm)),
    );

    return {
      subtotal: plan.subtotal,
      distanceKm,
      deliveryFee: plan.deliveryFee,
      deliveryFeeBeforeDiscount: plan.deliveryFeeBeforeDiscount,
      multiVendorDeliveryDiscountPercent:
        plan.multiVendorDeliveryDiscountPercent,
      multiVendorDeliveryDiscountAmount:
        plan.multiVendorDeliveryDiscountAmount,
      serviceFee: plan.serviceFee,
      driverBonusFee: plan.driverBonusFee,
      driverBonusPaidByCustomer: Boolean(plan.driverBonusPaidByCustomer),
      tax: plan.tax,
      coinsUsed: plan.coinsUsed,
      discount: plan.discount,
      coinsEarned: plan.coinsEarned,
      grandTotal: plan.grandTotal,
      upfrontAmount: plan.upfrontAmount,
      isSplit: plan.grouping.isSplit,
      vendorCount: uniqueVendorCount,
      branchCount: plan.portions.length,
      deliveryCount: plan.grouping.groups.length,
        groups: plan.groupPlans.map((gp) => ({
        sequence: gp.group.sequence,
        vendorIds: gp.vendorIds,
        vendorNames: gp.vendorNames,
        vendorNamesAr: gp.vendorNamesAr,
        vendorBranchIds: gp.group.stops
          .map((s) => s.vendorBranchId)
          .filter((id): id is string => Boolean(id)),
        subtotal: gp.subtotal,
        deliveryFee: gp.deliveryFee,
        serviceFee: gp.serviceFee,
        tax: gp.tax,
        discount: gp.discount,
        grandTotal: gp.grandTotal,
        distanceKm: gp.distanceKm,
        extraVendors: gp.group.extraVendorCount,
        splitReason: gp.group.splitReason,
      })),
    };
  }

  private toMultiVendorDto(dto: PlaceOrderDto): PlaceMultiVendorOrderDto {
    return {
      vendorIds: [dto.vendorId],
      paymentMethod: dto.paymentMethod,
      deliveryAddress: dto.deliveryAddress,
      deliveryLocation: dto.deliveryLocation,
      specialRequest: dto.specialRequest,
      coinsToUse: dto.coinsToUse,
    };
  }

  // ─── Place ────────────────────────────────────────────────────────────────

  /**
   * Create the single customer order with its vendor portions and delivery
   * groups. All writes happen in one transaction; a failure leaves nothing
   * behind (no orphan order, no partial stock movement, no double charge).
   */
  async placeOrder(
    actor: JwtAccessPayload,
    dto: PlaceMultiVendorOrderDto,
    idempotencyKey?: string,
  ) {
    const vendorIds = this.normaliseVendorIds(dto.vendorIds);
    return this.executePlaceOrder(actor, vendorIds, dto, idempotencyKey);
  }

  /**
   * Place a single-vendor order whose items span 2+ open branches using the
   * fulfillment + delivery-group pipeline.
   */
  async placeSingleVendorMultiBranch(
    actor: JwtAccessPayload,
    dto: PlaceOrderDto,
    idempotencyKey?: string,
  ) {
    return this.executePlaceOrder(
      actor,
      [dto.vendorId],
      this.toMultiVendorDto(dto),
      idempotencyKey,
    );
  }

  private async executePlaceOrder(
    actor: JwtAccessPayload,
    vendorIds: string[],
    dto: PlaceMultiVendorOrderDto,
    idempotencyKey?: string,
  ) {
    const clientOrderKey = idempotencyKey?.trim() || null;

    if (clientOrderKey) {
      const existing = await this.ordersRepository.findByClientOrderKeyForUser(
        clientOrderKey,
        actor.sub,
      );
      if (existing) {
        this.logger.log(
          `Multi-vendor order checkout idempotent replay: ${existing.orderNumber ?? existing.id} by user ${actor.sub}`,
        );
        if (
          typeof this.ordersRepository
            .findSplitSiblingsByClientOrderKeyForUser === 'function'
        ) {
          const siblings =
            await this.ordersRepository.findSplitSiblingsByClientOrderKeyForUser(
              clientOrderKey,
              actor.sub,
            );
          if (siblings.length > 0) {
            const allOrders = [existing, ...siblings].filter(Boolean);
            return {
              ...existing,
              isSplit: true,
              splitOrderCount: allOrders.length,
              splitOrders: allOrders.map((o) =>
                this.buildSplitOrderSummary(o),
              ),
            };
          }
        }
        return existing;
      }
    }

    const plan = await this.buildPlan(actor, vendorIds, dto);

    // Same fast-path gate as single-vendor checkout. The authoritative re-check
    // runs inside the transaction below (under the per-customer advisory lock),
    // so two racing checkouts cannot both pass.
    const activeOrderPolicy = await this.activePolicy.validateActiveOrderLimit(
      plan.customerId,
    );

    // When grouping cannot combine all stores into a single delivery trip due to
    // distance, create one independent Order per delivery group atomically so
    // the customer can track each order & driver separately.
    if (plan.groupPlans.length > 1) {
      return this.executePlaceSplitOrders(
        actor,
        vendorIds,
        dto,
        plan,
        activeOrderPolicy,
        clientOrderKey,
      );
    }

    const orderId = randomUUID();
    const orderNumber = await this.ordersRepository.generateOrderNumber();

    const vendorUserIds = Array.from(
      new Set(
        (
          await Promise.all(
            plan.portions.map((portion) =>
              this.ordersRepository.getVendorUserIds(
                portion.vendorId,
                portion.vendorBranchId,
              ),
            ),
          )
        ).flat(),
      ),
    );

    const placeActorSnapshot = await resolveOrderActorSnapshot(
      this.prisma,
      actor.sub,
      {
        vendorId: vendorIds.length === 1 ? vendorIds[0] : null,
      },
    );

    const created = await runOrderTxWithRetry(async (attempt) => {
      const txOrderId = attempt === 1 ? orderId : randomUUID();
      const txOrderNumber =
        attempt === 1
          ? orderNumber
          : await this.ordersRepository.generateOrderNumber();

      return this.prisma.$transaction(
        async (tx) => {
          // Serialize concurrent checkouts for the same customer FIRST so
          // concurrent duplicate retries with the same clientOrderKey hit the
          // idempotency fast-path instead of tripping active-order limits.
          await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('order-place:' || ${plan.customerId}::text))`;

          // Idempotency: the same clientOrderKey can never create a second order.
          if (clientOrderKey) {
            const existing = await tx.order.findUnique({
              where: { clientOrderKey },
              select: { id: true, orderNumber: true, customerId: true },
            });
            if (existing) {
              if (existing.customerId !== plan.customerId) {
                throw new ForbiddenException(OrderErrors.NOT_AUTHORIZED_VIEW);
              }
              return {
                id: existing.id,
                orderNumber: existing.orderNumber,
                created: false,
              };
            }
          }

          const liveActiveCount = await tx.order.count({
            where: {
              customerId: plan.customerId,
              status: {
                notIn: [OrderStatus.DELIVERED, OrderStatus.CANCELLED],
              },
            },
          });
          if (
            liveActiveCount > 0 &&
            liveActiveCount >= activeOrderPolicy.maxActive
          ) {
            throw new BadRequestException(
              OrderErrors.MAX_ACTIVE_ORDERS_REACHED,
            );
          }
          if (activeOrderPolicy.requirePriorDelivery && liveActiveCount > 0) {
            const hasCompletedOrder = await tx.order.findFirst({
              where: {
                customerId: plan.customerId,
                status: OrderStatus.DELIVERED,
              },
              select: { id: true },
            });
            if (!hasCompletedOrder) {
              throw new BadRequestException(
                OrderErrors.MAX_ACTIVE_ORDERS_REACHED,
              );
            }
          }

          // Re-validate vendor status inside the transaction (mirrors the
          // single-vendor path: never trust the estimate-time snapshot).
          const uniquePortionVendorIds = Array.from(
            new Set(plan.portions.map((p) => p.vendorId)),
          );
          const txVendors = await Promise.all(
            uniquePortionVendorIds.map((vId) =>
              tx.vendor.findUnique({
                where: { id: vId },
                select: { status: true, deletedAt: true },
              }),
            ),
          );
          for (const vendor of txVendors) {
            if (!vendor || vendor.deletedAt || vendor.status !== 'OPEN') {
              throw new BadRequestException(OrderErrors.VENDOR_NOT_ACCEPTING);
            }
          }

          const orderDistanceKm = this.round2(
            Math.max(
              0,
              ...plan.grouping.groups.map((g) => g.farthestToCustomerKm),
            ),
          );

          await tx.$executeRaw`
            INSERT INTO orders (
              id, "orderNumber", "clientOrderKey", type, "customerId",
              "zoneId", status, "paymentMethod", "paymentStatus",
              "deliveryAddress", "deliveryLocation",
              subtotal, "deliveryFee", "multiVendorDeliveryDiscountPercent", "multiVendorDeliveryDiscountAmount", "goldSurchargeAmount", "driverBonusFee", "serviceFee", tax,
              discount, "coinsUsed", "coinsEarned", "grandTotal", "upfrontAmount",
              "specialRequest", "distanceKm", "updatedAt"
            ) VALUES (
              ${txOrderId}, ${txOrderNumber}, ${clientOrderKey}, 'STANDARD'::"OrderType",
              ${plan.customerId}, ${plan.zoneId},
              'PENDING'::"OrderStatus", ${dto.paymentMethod}::"PaymentMethod",
              ${plan.grandTotal <= 0 ? 'COMPLETED' : 'PENDING'}::"PaymentStatus",
              ${dto.deliveryAddress},
              ST_SetSRID(ST_MakePoint(${plan.deliveryLng}, ${plan.deliveryLat}), 4326),
              ${plan.subtotal}, ${plan.deliveryFee}, ${plan.multiVendorDeliveryDiscountPercent}, ${plan.multiVendorDeliveryDiscountAmount}, ${Math.round(plan.goldSurchargeAmount ?? 0)}, ${plan.driverBonusFee},
              ${plan.serviceFee}, ${plan.tax}, ${plan.discount},
              ${plan.coinsUsed}, ${plan.coinsEarned}, ${plan.grandTotal}, ${plan.upfrontAmount},
              ${dto.specialRequest ?? null}, ${orderDistanceKm}, NOW()
            )
            ON CONFLICT ("clientOrderKey") DO NOTHING
          `;

          if (clientOrderKey) {
            const inserted = await tx.order.findUnique({
              where: { clientOrderKey },
              select: { id: true, orderNumber: true, customerId: true },
            });
            if (!inserted || inserted.id !== txOrderId) {
              if (inserted && inserted.customerId !== plan.customerId) {
                throw new ForbiddenException(OrderErrors.NOT_AUTHORIZED_VIEW);
              }
              this.logger.log(
                `Multi-vendor order concurrent idempotent replay: ${inserted?.orderNumber ?? inserted?.id ?? txOrderId} by user ${actor.sub}`,
              );
              return {
                id: inserted?.id ?? txOrderId,
                orderNumber: inserted?.orderNumber ?? txOrderNumber,
                created: false,
              };
            }
          }

          if (plan.coinsUsed > 0) {
            const result = await tx.customer.updateMany({
              where: {
                id: plan.customerId,
                coinBalance: { gte: plan.coinsUsed },
              },
              data: { coinBalance: { decrement: plan.coinsUsed } },
            });
            if (result.count === 0) {
              throw new BadRequestException(
                CustomerErrors.INSUFFICIENT_COIN_BALANCE,
              );
            }
            const customer = await tx.customer.findUnique({
              where: { id: plan.customerId },
              select: { coinBalance: true },
            });
            await tx.customerCoinTransaction.create({
              data: {
                customerId: plan.customerId,
                orderId: txOrderId,
                type: 'SPENT',
                amount: plan.coinsUsed,
                balanceAfter: customer!.coinBalance,
                description: `Used coins for order ${txOrderNumber}`,
              },
            });
          }

          // Acquire sorted stock row locks and redeem chat offers BEFORE
          // inserting order_items so concurrent checkouts on overlapping
          // products cannot deadlock (40P01) and fail fast on insufficient stock.
          const allPlannedItems = plan.portions.flatMap((p) => p.items);
          await this.stock.decrementForItems(tx, allPlannedItems);
          await redeemChatOfferMessagesInTx(tx, allPlannedItems, txOrderId);

          // Vendor portions — the independently fulfillable units.
          const stopKey = (vendorId: string, branchId?: string | null) =>
            `${vendorId}:${branchId ?? 'default'}`;
          const fulfillmentIds = new Map<string, string>();
          const plannedPortions = plan.portions.map((portion) => {
            const fulfillmentId = randomUUID();
            fulfillmentIds.set(
              stopKey(portion.vendorId, portion.vendorBranchId),
              fulfillmentId,
            );
            return { portion, fulfillmentId };
          });

          for (const { portion, fulfillmentId } of plannedPortions) {
            await tx.orderVendorFulfillment.create({
              data: {
                id: fulfillmentId,
                orderId: txOrderId,
                vendorId: portion.vendorId,
                vendorBranchId: portion.vendorBranchId,
                status: 'PENDING',
                subtotal: Math.round(portion.subtotal),
                commissionRate: portion.commissionRate,
                isContracted: portion.isContracted,
              },
            });
          }

          for (const { portion, fulfillmentId } of plannedPortions) {
            const itemRows = portion.items.map((item) => ({
              ...item,
              id: randomUUID(),
            }));

            await tx.orderItem.createMany({
              data: itemRows.map((item) => ({
                id: item.id,
                orderId: txOrderId,
                fulfillmentId,
                productId: item.productId,
                variantId: item.variantId,
                productName: item.productName,
                variantName: item.variantName,
                unitPrice: Math.round(item.unitPrice),
                quantity: item.quantity,
                selectedUnit: item.selectedUnit,
                baseUnitPrice: Math.round(item.baseUnitPrice),
                totalPrice: Math.round(item.totalPrice),
                specialRequest: item.specialRequest,
              })),
            });

            const options = itemRows.flatMap((item) =>
              item.options.map((o) => ({
                id: randomUUID(),
                orderItemId: item.id,
                optionId: o.optionId,
                optionName: o.optionName,
                groupName: o.groupName,
                priceAdded: Math.round(o.priceAdded),
              })),
            );
            if (options.length > 0) {
              await tx.orderItemOption.createMany({ data: options });
            }
          }

          // Delivery groups — one per planned route, each with its own fee.
          const singleVendorId = vendorIds.length === 1 ? vendorIds[0] : null;
          for (const [groupIndex, group] of plan.grouping.groups.entries()) {
            const groupId = randomUUID();
            await tx.orderDeliveryGroup.create({
              data: {
                id: groupId,
                orderId: txOrderId,
                sequence: group.sequence,
                status: 'PENDING',
                distanceKm: this.round2(group.farthestToCustomerKm),
                deliveryFee: this.feeFor(plan, group.sequence - 1),
                goldSurchargeAmount:
                  groupIndex === 0
                    ? Math.round(plan.goldSurchargeAmount ?? 0)
                    : 0,
                isPaymentCollector: groupIndex === 0,
              },
            });

            await tx.orderDeliveryGroupItem.createMany({
              data: group.stops.map((stop, index) => ({
                deliveryGroupId: groupId,
                fulfillmentId: fulfillmentIds.get(
                  stopKey(stop.vendorId, stop.vendorBranchId),
                )!,
                sequence: index + 1,
              })),
            });
          }

          await recordOrderStatusEventIdempotent(tx, {
            orderId: txOrderId,
            eventKey: `order_created:${txOrderId}`,
            status: 'PENDING',
            createdBy: actor.sub,
            actor: placeActorSnapshot,
          });

          await this.outbox.record(tx, {
            aggregateType: 'ORDER',
            aggregateId: txOrderId,
            version: 0,
            eventType: EVENTS.ORDER_CREATED,
            jobName: EVENT_JOBS.ORDER_CREATED,
            dedupeKey: `notify:order_created:${txOrderId}`,
            payload: {
              orderId: txOrderId,
              orderNumber: txOrderNumber,
              customerId: plan.customerId,
              customerUserId: actor.sub,
              actorUserId: actor.sub,
              vendorId: singleVendorId,
              vendorIds,
              vendorUserIds,
              grandTotal: plan.grandTotal,
              paymentMethod: dto.paymentMethod,
              orderType: 'STANDARD',
              revision: 0,
            },
          });

          return { id: txOrderId, orderNumber: txOrderNumber, created: true };
        },
        { maxWait: 10_000, timeout: 15_000 },
      );
    });

    if (created.created) {
      // Notify every vendor's staff that a new order is waiting for their
      // portion decision.
      this.eventEmitter.emit(
        EVENTS.ORDER_CREATED,
        new OrderCreatedEvent(
          created.id,
          created.orderNumber,
          plan.customerId,
          actor.sub,
          vendorIds.length === 1 ? vendorIds[0] : null,
          vendorUserIds,
          plan.grandTotal,
          dto.paymentMethod,
          'STANDARD',
          0,
          vendorIds,
        ),
      );

      this.logger.log(
        `Multi-vendor order placed: ${created.orderNumber} (${plan.portions.length} portions, ${plan.grouping.groups.length} groups, ${vendorUserIds.length} vendor users) by user ${actor.sub}`,
      );

      // Carts for all vendors are cleared best-effort after emitting ORDER_CREATED,
      // scoped to items updated at or before checkout so fast re-adds are never wiped.
      const clearedBefore = new Date();
      await Promise.allSettled(
        vendorIds.map((vendorId) =>
          this.cartService.clearCart(actor.sub, vendorId, clearedBefore),
        ),
      );
    }

    return this.ordersRepository.findById(created.id);
  }

  /**
   * Atomically create one independent Order per delivery group when distance
   * prevents combining stores into a single trip.
   */
  private async executePlaceSplitOrders(
    actor: JwtAccessPayload,
    vendorIds: string[],
    dto: PlaceMultiVendorOrderDto,
    plan: Awaited<ReturnType<OrdersMultiVendorService['buildPlan']>>,
    activeOrderPolicy: { maxActive: number; requirePriorDelivery: boolean },
    clientOrderKey: string | null,
  ) {
    const groupVendorUserIdsList = await Promise.all(
      plan.groupPlans.map(async (gp) =>
        Array.from(
          new Set(
            (
              await Promise.all(
                gp.portions.map((portion) =>
                  this.ordersRepository.getVendorUserIds(
                    portion.vendorId,
                    portion.vendorBranchId,
                  ),
                ),
              )
            ).flat(),
          ),
        ),
      ),
    );

    const initialOrderSeeds = await Promise.all(
      plan.groupPlans.map(async () => ({
        id: randomUUID(),
        orderNumber: await this.ordersRepository.generateOrderNumber(),
      })),
    );

    const placeActorSnapshots = await Promise.all(
      plan.groupPlans.map((gp) =>
        resolveOrderActorSnapshot(this.prisma, actor.sub, {
          vendorId: gp.singleVendorId,
        }),
      ),
    );

    const created = await runOrderTxWithRetry(async (attempt) => {
      const seeds =
        attempt === 1
          ? initialOrderSeeds
          : await Promise.all(
              plan.groupPlans.map(async () => ({
                id: randomUUID(),
                orderNumber: await this.ordersRepository.generateOrderNumber(),
              })),
            );

      return this.prisma.$transaction(
        async (tx) => {
          await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext('order-place:' || ${plan.customerId}::text))`;

          if (clientOrderKey) {
            const existing = await tx.order.findUnique({
              where: { clientOrderKey },
              select: { id: true, orderNumber: true, customerId: true },
            });
            if (existing) {
              if (existing.customerId !== plan.customerId) {
                throw new ForbiddenException(OrderErrors.NOT_AUTHORIZED_VIEW);
              }
              const siblingRows =
                typeof tx.order.findMany === 'function'
                  ? await tx.order.findMany({
                      where: {
                        clientOrderKey: {
                          startsWith: `${clientOrderKey}:split:`,
                        },
                        customerId: plan.customerId,
                      },
                      orderBy: { createdAt: 'asc' },
                      select: { id: true, orderNumber: true },
                    })
                  : [];
              return {
                entries: [
                  { id: existing.id, orderNumber: existing.orderNumber },
                  ...siblingRows,
                ],
                created: false,
              };
            }
          }

          const liveActiveCount = await tx.order.count({
            where: {
              customerId: plan.customerId,
              status: {
                notIn: [OrderStatus.DELIVERED, OrderStatus.CANCELLED],
              },
            },
          });
          if (
            liveActiveCount > 0 &&
            liveActiveCount >= activeOrderPolicy.maxActive
          ) {
            throw new BadRequestException(
              OrderErrors.MAX_ACTIVE_ORDERS_REACHED,
            );
          }
          if (activeOrderPolicy.requirePriorDelivery && liveActiveCount > 0) {
            const hasCompletedOrder = await tx.order.findFirst({
              where: {
                customerId: plan.customerId,
                status: OrderStatus.DELIVERED,
              },
              select: { id: true },
            });
            if (!hasCompletedOrder) {
              throw new BadRequestException(
                OrderErrors.MAX_ACTIVE_ORDERS_REACHED,
              );
            }
          }

          const uniquePortionVendorIds = Array.from(
            new Set(plan.portions.map((p) => p.vendorId)),
          );
          const txVendors = await Promise.all(
            uniquePortionVendorIds.map((vId) =>
              tx.vendor.findUnique({
                where: { id: vId },
                select: { status: true, deletedAt: true },
              }),
            ),
          );
          for (const vendor of txVendors) {
            if (!vendor || vendor.deletedAt || vendor.status !== 'OPEN') {
              throw new BadRequestException(OrderErrors.VENDOR_NOT_ACCEPTING);
            }
          }

          const insertSplitOrderRow = async (gi: number) => {
            const gp = plan.groupPlans[gi];
            const seed = seeds[gi];
            const splitKey = clientOrderKey
              ? gi === 0
                ? clientOrderKey
                : `${clientOrderKey}:split:${gi + 1}`
              : null;

            await tx.$executeRaw`
              INSERT INTO orders (
                id, "orderNumber", "clientOrderKey", type, "customerId",
                "zoneId", status, "paymentMethod", "paymentStatus",
                "deliveryAddress", "deliveryLocation",
                subtotal, "deliveryFee", "multiVendorDeliveryDiscountPercent", "multiVendorDeliveryDiscountAmount", "goldSurchargeAmount", "driverBonusFee", "serviceFee", tax,
                discount, "coinsUsed", "coinsEarned", "grandTotal", "upfrontAmount",
                "specialRequest", "distanceKm", "updatedAt"
              ) VALUES (
                ${seed.id}, ${seed.orderNumber}, ${splitKey}, 'STANDARD'::"OrderType",
                ${plan.customerId}, ${plan.zoneId},
                'PENDING'::"OrderStatus", ${dto.paymentMethod}::"PaymentMethod",
                ${gp.grandTotal <= 0 ? 'COMPLETED' : 'PENDING'}::"PaymentStatus",
                ${dto.deliveryAddress},
                ST_SetSRID(ST_MakePoint(${plan.deliveryLng}, ${plan.deliveryLat}), 4326),
                ${Math.round(gp.subtotal)}, ${Math.round(gp.deliveryFee)}, ${gp.multiVendorDeliveryDiscountPercent}, ${Math.round(gp.multiVendorDeliveryDiscountAmount)}, ${Math.round(gp.goldSurchargeAmount ?? 0)}, ${Math.round(gp.driverBonusFee)},
                ${Math.round(gp.serviceFee)}, ${Math.round(gp.tax)}, ${Math.round(gp.discount)},
                ${Math.round(gp.coinsUsed)}, ${Math.round(gp.coinsEarned)}, ${Math.round(gp.grandTotal)}, ${Math.round(gp.upfrontAmount)},
                ${dto.specialRequest ?? null}, ${gp.distanceKm}, NOW()
              )
              ON CONFLICT ("clientOrderKey") DO NOTHING
            `;
          };

          // Insert the primary split order FIRST and verify clientOrderKey ownership
          // BEFORE mutating stock or customer coins, so an idempotent ON CONFLICT
          // replay can never commit side-effect decrements.
          await insertSplitOrderRow(0);
          if (clientOrderKey) {
            const inserted = await tx.order.findUnique({
              where: { clientOrderKey },
              select: { id: true, orderNumber: true, customerId: true },
            });
            if (!inserted || inserted.id !== seeds[0].id) {
              if (inserted && inserted.customerId !== plan.customerId) {
                throw new ForbiddenException(OrderErrors.NOT_AUTHORIZED_VIEW);
              }
              const siblingRows =
                typeof tx.order.findMany === 'function'
                  ? await tx.order.findMany({
                      where: {
                        clientOrderKey: {
                          startsWith: `${clientOrderKey}:split:`,
                        },
                        customerId: plan.customerId,
                      },
                      orderBy: { createdAt: 'asc' },
                      select: { id: true, orderNumber: true },
                    })
                  : [];
              return {
                entries: [
                  {
                    id: inserted?.id ?? seeds[0].id,
                    orderNumber: inserted?.orderNumber ?? seeds[0].orderNumber,
                  },
                  ...siblingRows,
                ],
                created: false,
              };
            }
          }

          // Acquire sorted stock row locks ONCE across all split orders to
          // prevent deadlocks and ensure atomic all-or-nothing stock reservation.
          const allPlannedItems = plan.portions.flatMap((p) => p.items);
          await this.stock.decrementForItems(tx, allPlannedItems);

          let runningCoinBalance = 0;
          if (plan.coinsUsed > 0) {
            const coinResult = await tx.customer.updateMany({
              where: {
                id: plan.customerId,
                coinBalance: { gte: plan.coinsUsed },
              },
              data: { coinBalance: { decrement: plan.coinsUsed } },
            });
            if (coinResult.count === 0) {
              throw new BadRequestException(
                CustomerErrors.INSUFFICIENT_COIN_BALANCE,
              );
            }
            const updatedCustomer = await tx.customer.findUnique({
              where: { id: plan.customerId },
              select: { coinBalance: true },
            });
            runningCoinBalance =
              Number(updatedCustomer?.coinBalance ?? 0) + plan.coinsUsed;
          }

          const stopKey = (vendorId: string, branchId?: string | null) =>
            `${vendorId}:${branchId ?? 'default'}`;

          const createdEntries: Array<{
            id: string;
            orderNumber: string;
            groupIndex: number;
          }> = [];

          for (let gi = 0; gi < plan.groupPlans.length; gi++) {
            const gp = plan.groupPlans[gi];
            const seed = seeds[gi];
            if (gi > 0) {
              await insertSplitOrderRow(gi);
            }

            if (gp.coinsUsed > 0) {
              runningCoinBalance = Math.max(0, runningCoinBalance - gp.coinsUsed);
              await tx.customerCoinTransaction.create({
                data: {
                  customerId: plan.customerId,
                  orderId: seed.id,
                  type: 'SPENT',
                  amount: gp.coinsUsed,
                  balanceAfter: runningCoinBalance,
                  description: `Used coins for order ${seed.orderNumber}`,
                },
              });
            }

            const gpItems = gp.portions.flatMap((p) => p.items);
            await redeemChatOfferMessagesInTx(tx, gpItems, seed.id);

            const fulfillmentIds = new Map<string, string>();
            const fulfillmentIdsByVendor = new Map<string, string>();
            const plannedPortions = gp.portions.map((portion) => {
              const fulfillmentId = randomUUID();
              fulfillmentIds.set(
                stopKey(portion.vendorId, portion.vendorBranchId),
                fulfillmentId,
              );
              if (!fulfillmentIdsByVendor.has(portion.vendorId)) {
                fulfillmentIdsByVendor.set(portion.vendorId, fulfillmentId);
              }
              return { portion, fulfillmentId };
            });

            for (const { portion, fulfillmentId } of plannedPortions) {
              await tx.orderVendorFulfillment.create({
                data: {
                  id: fulfillmentId,
                  orderId: seed.id,
                  vendorId: portion.vendorId,
                  vendorBranchId: portion.vendorBranchId,
                  status: 'PENDING',
                  subtotal: Math.round(portion.subtotal),
                  commissionRate: portion.commissionRate,
                  isContracted: portion.isContracted,
                },
              });
            }

            for (const { portion, fulfillmentId } of plannedPortions) {
              const itemRows = portion.items.map((item) => ({
                ...item,
                id: randomUUID(),
              }));

              await tx.orderItem.createMany({
                data: itemRows.map((item) => ({
                  id: item.id,
                  orderId: seed.id,
                  fulfillmentId,
                  productId: item.productId,
                  variantId: item.variantId,
                  productName: item.productName,
                  variantName: item.variantName,
                  unitPrice: Math.round(item.unitPrice),
                  quantity: item.quantity,
                  selectedUnit: item.selectedUnit,
                  baseUnitPrice: Math.round(item.baseUnitPrice),
                  totalPrice: Math.round(item.totalPrice),
                  specialRequest: item.specialRequest,
                })),
              });

              const options = itemRows.flatMap((item) =>
                item.options.map((o) => ({
                  id: randomUUID(),
                  orderItemId: item.id,
                  optionId: o.optionId,
                  optionName: o.optionName,
                  groupName: o.groupName,
                  priceAdded: Math.round(o.priceAdded),
                })),
              );
              if (options.length > 0) {
                await tx.orderItemOption.createMany({ data: options });
              }
            }

            const groupId = randomUUID();
            await tx.orderDeliveryGroup.create({
              data: {
                id: groupId,
                orderId: seed.id,
                sequence: 1,
                status: 'PENDING',
                distanceKm: gp.distanceKm,
                deliveryFee: gp.deliveryFee,
                goldSurchargeAmount: Math.round(gp.goldSurchargeAmount ?? 0),
                isPaymentCollector: true,
              },
            });

            await tx.orderDeliveryGroupItem.createMany({
              data: gp.group.stops.map((stop, index) => ({
                deliveryGroupId: groupId,
                fulfillmentId:
                  fulfillmentIds.get(
                    stopKey(stop.vendorId, stop.vendorBranchId),
                  ) ?? fulfillmentIdsByVendor.get(stop.vendorId)!,
                sequence: index + 1,
              })),
            });

            await recordOrderStatusEventIdempotent(tx, {
              orderId: seed.id,
              eventKey: `order_created:${seed.id}`,
              status: 'PENDING',
              createdBy: actor.sub,
              actor: placeActorSnapshots[gi],
            });

            await this.outbox.record(tx, {
              aggregateType: 'ORDER',
              aggregateId: seed.id,
              version: 0,
              eventType: EVENTS.ORDER_CREATED,
              jobName: EVENT_JOBS.ORDER_CREATED,
              dedupeKey: `notify:order_created:${seed.id}`,
              payload: {
                orderId: seed.id,
                orderNumber: seed.orderNumber,
                customerId: plan.customerId,
                customerUserId: actor.sub,
                actorUserId: actor.sub,
                vendorId: gp.singleVendorId,
                vendorIds: gp.vendorIds,
                vendorUserIds: groupVendorUserIdsList[gi],
                grandTotal: gp.grandTotal,
                paymentMethod: dto.paymentMethod,
                orderType: 'STANDARD',
                revision: 0,
              },
            });

            createdEntries.push({
              id: seed.id,
              orderNumber: seed.orderNumber,
              groupIndex: gi,
            });
          }

          return { entries: createdEntries, created: true };
        },
        { maxWait: 10_000, timeout: 15_000 },
      );
    });

    if (created.created) {
      for (const entry of created.entries) {
        const gi = 'groupIndex' in entry ? entry.groupIndex : 0;
        const gp = plan.groupPlans[gi];
        const gpVendorUserIds = groupVendorUserIdsList[gi] ?? [];

        this.eventEmitter.emit(
          EVENTS.ORDER_CREATED,
          new OrderCreatedEvent(
            entry.id,
            entry.orderNumber,
            plan.customerId,
            actor.sub,
            gp?.singleVendorId ?? null,
            gpVendorUserIds,
            gp?.grandTotal ?? 0,
            dto.paymentMethod,
            'STANDARD',
            0,
            gp?.vendorIds ?? vendorIds,
          ),
        );
      }

      this.logger.log(
        `Split multi-vendor checkout into ${created.entries.length} independent orders (${created.entries.map((e) => e.orderNumber).join(', ')}) by user ${actor.sub}`,
      );

      const clearedBefore = new Date();
      await Promise.allSettled(
        vendorIds.map((vendorId) =>
          this.cartService.clearCart(actor.sub, vendorId, clearedBefore),
        ),
      );
    }

    const loadedOrders = (
      await Promise.all(
        created.entries.map((e) => this.ordersRepository.findById(e.id)),
      )
    ).filter(Boolean);

    const primaryOrder = loadedOrders[0];
    if (!primaryOrder) return null;

    if (loadedOrders.length <= 1) {
      return primaryOrder;
    }

    return {
      ...primaryOrder,
      isSplit: true,
      splitOrderCount: loadedOrders.length,
      splitOrders: loadedOrders.map((o) => this.buildSplitOrderSummary(o)),
    };
  }

  private buildSplitOrderSummary(order: any) {
    const fulfillments = Array.isArray(order?.vendorFulfillments)
      ? order.vendorFulfillments
      : [];
    const nameEnList: string[] = [];
    const nameArList: string[] = [];
    if (order?.vendor?.storeName) nameEnList.push(order.vendor.storeName);
    if (order?.vendor?.storeNameAr) nameArList.push(order.vendor.storeNameAr);
    if (nameEnList.length === 0 && nameArList.length === 0) {
      for (const f of fulfillments) {
        if (f?.vendor?.storeName && !nameEnList.includes(f.vendor.storeName)) {
          nameEnList.push(f.vendor.storeName);
        }
        if (
          f?.vendor?.storeNameAr &&
          !nameArList.includes(f.vendor.storeNameAr)
        ) {
          nameArList.push(f.vendor.storeNameAr);
        }
      }
    }

    return {
      id: order.id,
      orderNumber: order.orderNumber ?? '',
      vendorId: order.vendorId ?? fulfillments[0]?.vendorId ?? null,
      vendorName: nameEnList.length > 0 ? nameEnList.join(' + ') : null,
      vendorNameAr:
        nameArList.length > 0
          ? nameArList.join(' + ')
          : nameEnList.length > 0
            ? nameEnList.join(' + ')
            : null,
      subtotal: Number(order.subtotal ?? 0),
      deliveryFee: Number(order.deliveryFee ?? 0),
      grandTotal: Number(order.grandTotal ?? 0),
      distanceKm:
        order.distanceKm != null ? Number(order.distanceKm) : null,
      status: String(order.status ?? 'PENDING'),
    };
  }

  // ─── Planning ─────────────────────────────────────────────────────────────

  private async buildPlan(
    actor: JwtAccessPayload,
    vendorIds: string[],
    dto: PlaceMultiVendorOrderDto,
  ) {
    const settings = await this.platformSettings.getSettings();
    const maxStopsLimit = Number(settings.maxMultiVendorVendors ?? 5);
    if (
      Number.isFinite(maxStopsLimit) &&
      maxStopsLimit >= 1 &&
      vendorIds.length > maxStopsLimit
    ) {
      throw new BadRequestException(OrderErrors.MULTI_VENDOR_LIMIT_EXCEEDED);
    }
    const customer = await this.prisma.customer.findUnique({
      where: { userId: actor.sub },
      select: { id: true, coinBalance: true },
    });
    if (!customer) {
      throw new NotFoundException(CustomerErrors.CUSTOMER_NOT_FOUND);
    }

    const deliveryLng = Number(dto.deliveryLocation?.[0]);
    const deliveryLat = Number(dto.deliveryLocation?.[1]);
    if (!Number.isFinite(deliveryLng) || !Number.isFinite(deliveryLat)) {
      throw new BadRequestException(CustomerErrors.OUT_OF_DELIVERY_ZONES);
    }

    const zone = await this.ordersRepository.getZoneAtLocation(
      deliveryLng,
      deliveryLat,
    );
    if (!zone) {
      throw new BadRequestException(CustomerErrors.OUT_OF_DELIVERY_ZONES);
    }

    const portions: Array<{
      vendorId: string;
      vendorName: string | null;
      vendorNameAr: string | null;
      vendorBranchId: string | null;
      commissionRate: number;
      isContracted: boolean;
      subtotal: number;
      items: OrderItemData[];
      stop: VendorStop;
    }> = [];

    for (const vendorId of vendorIds) {
      const { cart } = await this.cartService.validateForCheckout(
        actor.sub,
        vendorId,
      );

      const vendor = await this.prisma.vendor.findUnique({
        where: { id: vendorId },
        select: {
          id: true,
          storeName: true,
          storeNameAr: true,
          status: true,
          commissionRate: true,
          isContracted: true,
          deletedAt: true,
        },
      });
      if (!vendor || vendor.deletedAt || vendor.status !== 'OPEN') {
        throw new BadRequestException(OrderErrors.VENDOR_NOT_ACCEPTING);
      }

      const branchPortions = await this.branchAllocator.allocateForVendorCart({
        vendorId,
        deliveryLng,
        deliveryLat,
        zoneId: zone.id,
        cart,
      });

      for (const allocated of branchPortions) {
        portions.push({
          vendorId,
          vendorName: (vendor as any).storeName ?? null,
          vendorNameAr: (vendor as any).storeNameAr ?? null,
          vendorBranchId: allocated.branch.id,
          commissionRate: Number(
            allocated.branch.commissionRate ??
              vendor.commissionRate ??
              settings.defaultCommissionRate ??
              10,
          ),
          isContracted: vendor.isContracted ?? false,
          subtotal: allocated.subtotal,
          items: this.mapCartItemsToOrderItems(allocated.items),
          stop: {
            vendorId,
            vendorBranchId: allocated.branch.id,
            lng: allocated.branch.lng,
            lat: allocated.branch.lat,
          },
        });
      }
    }

    const allocatedBranchIds = Array.from(
      new Set(
        portions
          .map((p) => p.vendorBranchId)
          .filter((id): id is string => Boolean(id)),
      ),
    );
    if (allocatedBranchIds.length > 0) {
      const branchOverrides = await this.prisma.vendorBranch.findMany({
        where: { id: { in: allocatedBranchIds } },
        select: { id: true, isContracted: true, commissionRate: true },
      });
      const branchOverrideMap = new Map(branchOverrides.map((b) => [b.id, b]));
      for (const p of portions) {
        if (!p.vendorBranchId) continue;
        const b = branchOverrideMap.get(p.vendorBranchId);
        if (!b) continue;
        if (b.isContracted != null) {
          p.isContracted = b.isContracted;
        }
        if (b.commissionRate != null) {
          p.commissionRate = Number(b.commissionRate);
        }
      }
    }

    const uniqueVendorCount = new Set(portions.map((p) => p.vendorId)).size;
    const uniqueBranchCount = new Set(
      portions
        .map((p) => p.vendorBranchId)
        .filter((id): id is string => Boolean(id)),
    ).size;
    const effectiveStopCount = Math.max(
      uniqueVendorCount,
      uniqueBranchCount,
      portions.length,
    );
    if (
      Number.isFinite(maxStopsLimit) &&
      maxStopsLimit >= 1 &&
      effectiveStopCount > maxStopsLimit
    ) {
      throw new BadRequestException(OrderErrors.MULTI_VENDOR_LIMIT_EXCEEDED);
    }

    const grouping: GroupingResult = await this.grouping.planForCheckout(
      portions.map((p) => p.stop),
      { lng: deliveryLng, lat: deliveryLat },
    );
    if (grouping.groups.length === 0) {
      throw new BadRequestException(OrderErrors.NO_DELIVERY_GROUPS);
    }

    // Enrich each group's stop distances with OSRM road driving distances when available
    // so multi-vendor fees and stored group distances match store cards and Google Maps.
    const groupStopDists: number[][] = [];
    for (const g of grouping.groups) {
      let stopDists: number[];
      if (g.stops.length > 0 && this.routingService) {
        try {
          const roadResults =
            await this.routingService.computeRoadDistancesToDestination(
              g.stops.map((stop) => ({ lng: stop.lng, lat: stop.lat })),
              { lng: deliveryLng, lat: deliveryLat },
            );
          stopDists = roadResults.map((r, idx) =>
            Number.isFinite(r.distanceKm) && r.distanceKm >= 0
              ? r.distanceKm
              : haversineKm(g.stops[idx], { lng: deliveryLng, lat: deliveryLat }),
          );
        } catch {
          stopDists = g.stops.map((stop) =>
            haversineKm(stop, { lng: deliveryLng, lat: deliveryLat }),
          );
        }
      } else if (g.stops.length > 0) {
        stopDists = g.stops.map((stop) =>
          haversineKm(stop, { lng: deliveryLng, lat: deliveryLat }),
        );
      } else {
        stopDists = [g.farthestToCustomerKm];
      }

      if (stopDists.length > 0) {
        g.farthestToCustomerKm = Math.max(...stopDists);
      }
      groupStopDists.push(stopDists);
    }

    const maxRadius = Number(settings.maxDeliveryRadiusKm ?? 1500);
    if (
      maxRadius > 0 &&
      grouping.groups.some((g) => g.farthestToCustomerKm > maxRadius)
    ) {
      throw new BadRequestException(CustomerErrors.OUT_OF_DELIVERY_ZONES);
    }

    const subtotal = portions.reduce((s, p) => s + p.subtotal, 0);
    const minOrder = Number(
      zone.minOrderAmountOverride ?? settings.minOrderAmount,
    );
    if (minOrder > 0 && subtotal < minOrder) {
      throw new BadRequestException(OrderErrors.MIN_ORDER_AMOUNT_NOT_MET);
    }

    // Option 1: Calculate delivery fee based on each stop's road distance to the customer.
    // When 2+ vendor stops share the same delivery trip (1 driver), their individual
    // distance fees are summed and discounted by multiVendorDeliveryDiscountPercent.
    // For single-stop trips (isolated or split deliveries), no bundle discount applies.
    const groupFees: number[] = [];
    const rawGroupFees: number[] = [];
    const groupDiscountPercents: number[] = [];
    const groupDiscountAmounts: number[] = [];
    let appliedMultiVendorDiscountPercent = 0;
    const configuredMvDiscountPercent = Math.max(
      0,
      Math.min(100, Number(settings.multiVendorDeliveryDiscountPercent ?? 20)),
    );

    for (let gi = 0; gi < grouping.groups.length; gi++) {
      const stopDists = groupStopDists[gi];

      if (
        typeof this.platformSettings.calculateGroupDeliveryFeeBreakdown ===
        'function'
      ) {
        const bd =
          await this.platformSettings.calculateGroupDeliveryFeeBreakdown(
            stopDists,
            zone.baseDeliveryFeeOverride ?? null,
            settings,
            false,
          );
        groupFees.push(bd.finalFee);
        rawGroupFees.push(bd.rawFee);
        groupDiscountPercents.push(bd.discountPercent);
        groupDiscountAmounts.push(bd.discountAmount);
        if (bd.discountPercent > 0) {
          appliedMultiVendorDiscountPercent = bd.discountPercent;
        }
      } else {
        const fee =
          typeof this.platformSettings.calculateGroupDeliveryFee === 'function'
            ? await this.platformSettings.calculateGroupDeliveryFee(
                stopDists,
                zone.baseDeliveryFeeOverride ?? null,
                settings,
                false,
              )
            : await (async () => {
                let rawSum = 0;
                for (const d of stopDists) {
                  rawSum += await this.platformSettings.calculateDeliveryFee(
                    d,
                    zone.baseDeliveryFeeOverride ?? null,
                    null,
                    true,
                    settings,
                    null,
                    false,
                  );
                }
                if (stopDists.length <= 1) {
                  return Math.max(
                    Number(settings.minDeliveryFee ?? 15),
                    Math.round(rawSum),
                  );
                }
                return Math.max(
                  Number(settings.minDeliveryFee ?? 15),
                  Math.round(rawSum * (1 - configuredMvDiscountPercent / 100)),
                );
              })();

        let rawFee = fee;
        let grpDiscountPct = 0;
        if (stopDists.length > 1 && configuredMvDiscountPercent > 0) {
          grpDiscountPct = configuredMvDiscountPercent;
          appliedMultiVendorDiscountPercent = configuredMvDiscountPercent;
          if (typeof this.platformSettings.calculateDeliveryFee === 'function') {
            let rawSum = 0;
            for (const d of stopDists) {
              rawSum += await this.platformSettings.calculateDeliveryFee(
                d,
                zone.baseDeliveryFeeOverride ?? null,
                null,
                true,
                settings,
                null,
                false,
              );
            }
            rawFee = Math.max(
              fee,
              Math.max(Number(settings.minDeliveryFee ?? 15), Math.round(rawSum)),
            );
          }
        }
        groupFees.push(fee);
        rawGroupFees.push(rawFee);
        groupDiscountPercents.push(grpDiscountPct);
        groupDiscountAmounts.push(Math.max(0, rawFee - fee));
      }
    }

    const perOrderGoldSurcharge = resolveGoldSurchargeAmount(settings);
    const isSplitOrder = grouping.groups.length > 1;
    for (let gi = 0; gi < groupFees.length; gi++) {
      if (perOrderGoldSurcharge > 0 && (isSplitOrder || gi === 0)) {
        groupFees[gi] = Math.round(groupFees[gi] + perOrderGoldSurcharge);
        rawGroupFees[gi] = Math.round(rawGroupFees[gi] + perOrderGoldSurcharge);
      }
    }

    const goldSurchargeAmount = isSplitOrder
      ? perOrderGoldSurcharge * groupFees.length
      : perOrderGoldSurcharge;
    const perOrderDriverBonusFee = resolveActiveDriverBonusFee(settings);
    const driverBonusPaidByCustomer = Boolean(
      settings.driverBonusPaidByCustomer,
    );

    const stopKey = (vendorId: string, branchId?: string | null) =>
      `${vendorId}:${branchId ?? 'default'}`;
    const portionByStopKey = new Map<string, (typeof portions)[number]>();
    const portionByVendorId = new Map<string, (typeof portions)[number]>();
    for (const p of portions) {
      portionByStopKey.set(stopKey(p.vendorId, p.vendorBranchId), p);
      if (!portionByVendorId.has(p.vendorId)) {
        portionByVendorId.set(p.vendorId, p);
      }
    }

    // Build per-group order plans so split checkouts create exact, self-contained
    // independent orders whose totals sum cleanly to the checkout estimate.
    const rawGroupPlans = grouping.groups.map((g, gi) => {
      const gpPortions = g.stops
        .map(
          (s) =>
            portionByStopKey.get(stopKey(s.vendorId, s.vendorBranchId)) ??
            (!s.vendorBranchId ? portionByVendorId.get(s.vendorId) : undefined),
        )
        .filter((p): p is (typeof portions)[number] => Boolean(p));
      const gpVendorIds = Array.from(new Set(gpPortions.map((p) => p.vendorId)));
      const gpVendorNames = Array.from(
        new Set(
          gpPortions
            .map((p) => p.vendorName)
            .filter((n): n is string => Boolean(n)),
        ),
      );
      const gpVendorNamesAr = Array.from(
        new Set(
          gpPortions
            .map((p) => p.vendorNameAr ?? p.vendorName)
            .filter((n): n is string => Boolean(n)),
        ),
      );
      const gpSubtotal = gpPortions.reduce((s, p) => s + p.subtotal, 0);
      const gpServiceFee = this.serviceFeeFor(gpPortions);
      const gpTax = ceilMoneyWholeEgp(
        (gpSubtotal + gpServiceFee) * (Number(settings.defaultTaxRate) / 100),
      );
      const gpDeliveryFee = groupFees[gi] ?? 0;
      const gpDeliveryFeeBeforeDiscount = rawGroupFees[gi] ?? gpDeliveryFee;
      const gpGoldSurcharge =
        isSplitOrder || gi === 0 ? perOrderGoldSurcharge : 0;
      const gpDriverBonusFee = perOrderDriverBonusFee;
      const gpCustomerBonusFee = driverBonusPaidByCustomer
        ? gpDriverBonusFee
        : 0;
      const gpPreDiscount =
        gpSubtotal +
        gpDeliveryFee +
        gpServiceFee +
        gpTax +
        gpCustomerBonusFee;

      return {
        group: g,
        portions: gpPortions,
        vendorIds: gpVendorIds,
        vendorNames: gpVendorNames,
        vendorNamesAr: gpVendorNamesAr,
        singleVendorId:
          gpPortions.length === 1 ? gpPortions[0].vendorId : null,
        singleVendorBranchId:
          gpPortions.length === 1 ? gpPortions[0].vendorBranchId : null,
        distanceKm: this.round2(g.farthestToCustomerKm),
        subtotal: gpSubtotal,
        deliveryFee: gpDeliveryFee,
        deliveryFeeBeforeDiscount: gpDeliveryFeeBeforeDiscount,
        multiVendorDeliveryDiscountPercent: groupDiscountPercents[gi] ?? 0,
        multiVendorDeliveryDiscountAmount: groupDiscountAmounts[gi] ?? 0,
        goldSurchargeAmount: gpGoldSurcharge,
        driverBonusFee: gpDriverBonusFee,
        serviceFee: gpServiceFee,
        tax: gpTax,
        preDiscount: gpPreDiscount,
      };
    });

    const totalPreDiscount = rawGroupPlans.reduce(
      (sum, gp) => sum + gp.preDiscount,
      0,
    );

    const groupPlans: Array<
      (typeof rawGroupPlans)[number] & {
        coinsUsed: number;
        discount: number;
        grandTotal: number;
        coinsEarned: number;
        upfrontAmount: number;
      }
    > = [];

    if (!isSplitOrder) {
      const gp = rawGroupPlans[0];
      const pricing = applyOrderCoinsAndUpfront({
        preDiscountTotal: gp.preDiscount,
        coinsToUse: dto.coinsToUse,
        coinBalance: Number(customer.coinBalance ?? 0),
        paymentMethod: dto.paymentMethod,
        settings,
      });
      groupPlans.push({ ...gp, ...pricing });
    } else {
      // Determine total coins eligible across the whole checkout, then allocate
      // across the independent split orders proportionally to their pre-discount totals.
      const overallCoinCheck = applyOrderCoinsAndUpfront({
        preDiscountTotal: totalPreDiscount,
        coinsToUse: dto.coinsToUse,
        coinBalance: Number(customer.coinBalance ?? 0),
        paymentMethod: dto.paymentMethod,
        settings,
      });
      const coinValue = Number(settings.coinValue ?? 0) || 0;
      const perGroupMaxCoins = rawGroupPlans.map((gp) => {
        if (coinValue <= 0) return 0;
        return Math.max(0, Math.floor(gp.preDiscount / coinValue));
      });
      const allocatedCoins = new Array<number>(rawGroupPlans.length).fill(0);
      let remainingCoins = overallCoinCheck.coinsUsed;
      if (remainingCoins > 0 && totalPreDiscount > 0) {
        for (let gi = 0; gi < rawGroupPlans.length; gi++) {
          const share = Math.floor(
            (overallCoinCheck.coinsUsed * rawGroupPlans[gi].preDiscount) /
              totalPreDiscount,
          );
          const take = Math.min(share, perGroupMaxCoins[gi], remainingCoins);
          allocatedCoins[gi] = take;
          remainingCoins -= take;
        }
        for (
          let gi = 0;
          gi < rawGroupPlans.length && remainingCoins > 0;
          gi++
        ) {
          const headroom = Math.max(
            0,
            perGroupMaxCoins[gi] - allocatedCoins[gi],
          );
          const extra = Math.min(headroom, remainingCoins);
          allocatedCoins[gi] += extra;
          remainingCoins -= extra;
        }
      }

      const splitCoinSettings = { ...settings, minCoinsToUse: 0 };
      for (let gi = 0; gi < rawGroupPlans.length; gi++) {
        const gp = rawGroupPlans[gi];
        const pricing = applyOrderCoinsAndUpfront({
          preDiscountTotal: gp.preDiscount,
          coinsToUse: allocatedCoins[gi],
          coinBalance: allocatedCoins[gi],
          paymentMethod: dto.paymentMethod,
          settings: splitCoinSettings,
        });
        groupPlans.push({ ...gp, ...pricing });
      }
    }

    const deliveryFee = groupPlans.reduce((s, gp) => s + gp.deliveryFee, 0);
    const deliveryFeeBeforeDiscount = groupPlans.reduce(
      (s, gp) => s + gp.deliveryFeeBeforeDiscount,
      0,
    );
    const multiVendorDeliveryDiscountAmount = groupPlans.reduce(
      (s, gp) => s + gp.multiVendorDeliveryDiscountAmount,
      0,
    );
    const multiVendorDeliveryDiscountPercent =
      multiVendorDeliveryDiscountAmount > 0
        ? appliedMultiVendorDiscountPercent
        : 0;
    const serviceFee = groupPlans.reduce((s, gp) => s + gp.serviceFee, 0);
    const tax = groupPlans.reduce((s, gp) => s + gp.tax, 0);
    const driverBonusFee = groupPlans.reduce(
      (s, gp) => s + gp.driverBonusFee,
      0,
    );
    const coinsUsed = groupPlans.reduce((s, gp) => s + gp.coinsUsed, 0);
    const discount = groupPlans.reduce((s, gp) => s + gp.discount, 0);
    const grandTotal = groupPlans.reduce((s, gp) => s + gp.grandTotal, 0);
    const coinsEarned = groupPlans.reduce((s, gp) => s + gp.coinsEarned, 0);
    const upfrontAmount = groupPlans.reduce((s, gp) => s + gp.upfrontAmount, 0);

    return {
      customerId: customer.id,
      zoneId: zone.id,
      deliveryLng,
      deliveryLat,
      portions,
      grouping,
      groupFees,
      groupPlans,
      subtotal,
      deliveryFee,
      deliveryFeeBeforeDiscount,
      multiVendorDeliveryDiscountPercent,
      multiVendorDeliveryDiscountAmount,
      goldSurchargeAmount,
      serviceFee,
      tax,
      discount,
      coinsUsed,
      coinsEarned,
      grandTotal,
      upfrontAmount,
      driverBonusFee,
      driverBonusPaidByCustomer,
    };
  }

  private serviceFeeFor(
    portions: Array<{
      subtotal: number;
      commissionRate: number;
      isContracted: boolean;
    }>,
  ): number {
    // Mirrors the single-vendor rule: uncontracted stores charge commission as
    // a service fee; contracted stores absorb commission from subtotal.
    return portions.reduce((sum, p) => {
      if (p.isContracted) return sum;
      return sum + ceilMoneyWholeEgp(p.subtotal * (p.commissionRate / 100));
    }, 0);
  }

  private feeFor(plan: { groupFees: number[] }, index: number): number {
    return plan.groupFees[index] ?? 0;
  }

  private round2(n: number): number {
    return Math.round(n * 100) / 100;
  }

  private mapCartItemsToOrderItems(items: any[]): OrderItemData[] {
    return items.map((i: any) => {
      const rawOptions = i.options ?? i.selectedOptions ?? [];
      return {
        productId: i.productId ?? null,
        variantId: i.variantId ?? null,
        productName: i.product?.name ?? 'Unknown Product',
        variantName: i.variant?.name ?? null,
        unitPrice: Math.round(i.unitPrice),
        quantity: i.quantity,
        selectedUnit: i.selectedUnit,
        baseUnitPrice:
          Math.round(i.unitPrice) -
          rawOptions.reduce(
            (s: number, o: any) => s + Math.round(Number(o.priceAdded)),
            0,
          ),
        totalPrice: Math.round(i.totalPrice),
        specialRequest: i.specialRequest ?? null,
        offerMessageId: i.offerMessageId ?? null,
        options: rawOptions.map((o: any) => ({
          optionId: o.id ?? o.optionId,
          optionName: o.name ?? o.optionName,
          groupName: o.groupName ?? null,
          priceAdded: Math.round(Number(o.priceAdded)),
        })),
      };
    });
  }

  private normaliseVendorIds(ids: string[]): string[] {
    const unique = Array.from(new Set((ids ?? []).filter(Boolean)));
    if (unique.length < 2) {
      throw new BadRequestException(OrderErrors.MULTI_VENDOR_NOT_ALLOWED);
    }
    return unique;
  }
}
