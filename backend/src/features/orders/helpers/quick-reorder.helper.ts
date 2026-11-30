import { evaluateBranchEffectiveOpen } from '../../vendors/helpers/vendor-schedule.helper';
import type { QuickReorderItemDto } from '../dto/order.dto';

export interface QuickReorderOptionGroupRecord {
  id: string;
  isRequired: boolean;
  minSelect: number;
  maxSelect: number;
  options: Array<{
    id: string;
    name: string;
    nameAr?: string | null;
    priceAdded: number;
    isActive?: boolean;
  }>;
}

export interface QuickReorderOfferRecord {
  id?: string;
  variantId?: string | null;
  offerPrice: number;
  originalPrice?: number | null;
  isActive: boolean;
  startDate: Date | string | null;
  endDate: Date | string | null;
}

export interface QuickReorderBranchRecord {
  isOpen?: boolean;
  is24Hours?: boolean | null;
  isScheduleActive?: boolean | null;
  workingHours?: unknown;
}

export interface QuickReorderOrderItemRecord {
  productId: string | null;
  variantId: string | null;
  selectedUnit: string | null;
  order: {
    id: string;
    createdAt: Date | string;
  };
  selectedOptions: Array<{
    optionId: string | null;
    option?: {
      id: string;
      name: string;
      nameAr?: string | null;
      priceAdded: number;
      isActive: boolean;
    } | null;
  }>;
  product: {
    id: string;
    vendorId: string;
    name: string;
    nameAr?: string | null;
    imageUrl?: string | null;
    basePrice: number | null;
    comparePrice?: number | null;
    sellByStrip: boolean;
    stripsPerPackage?: number | null;
    hasVariants: boolean;
    stock?: number | null;
    tracksStock: boolean;
    isActive: boolean;
    deletedAt?: Date | string | null;
    offers?: QuickReorderOfferRecord[];
    optionGroups?: QuickReorderOptionGroupRecord[];
    vendor?: {
      id: string;
      storeName: string;
      storeNameAr?: string | null;
      logo?: string | null;
      status: string;
      deletedAt?: Date | string | null;
      branches?: QuickReorderBranchRecord[];
    } | null;
  } | null;
  variant?: {
    id: string;
    name: string;
    nameAr?: string | null;
    imageUrl?: string | null;
    basePrice: number;
    comparePrice?: number | null;
    stock?: number | null;
    tracksStock: boolean;
    isActive: boolean;
    optionGroups?: QuickReorderOptionGroupRecord[];
  } | null;
}

function isVendorEffectivelyOpen(
  vendor: NonNullable<NonNullable<QuickReorderOrderItemRecord['product']>['vendor']>,
  now: Date,
): { status: string; isOpen: boolean } {
  if (vendor.status !== 'OPEN') {
    return { status: vendor.status, isOpen: false };
  }
  const branches = Array.isArray(vendor.branches) ? vendor.branches : [];
  if (branches.length === 0) {
    return { status: 'OPEN', isOpen: true };
  }
  const anyBranchOpen = branches.some((b) =>
    evaluateBranchEffectiveOpen(
      {
        isOpen: b.isOpen !== false,
        is24Hours: b.is24Hours === true,
        isScheduleActive: b.isScheduleActive !== false,
        workingHours: b.workingHours,
      },
      now,
    ).isOpen,
  );
  return {
    status: anyBranchOpen ? 'OPEN' : 'CLOSED',
    isOpen: anyBranchOpen,
  };
}

/**
 * Mirrors CartService.validateOptions / validateOptionGroups so every returned
 * Quick Reorder entry is guaranteed to succeed on a single-tap `+` add-to-cart.
 */
function areOptionsValidForQuickAdd(
  product: NonNullable<QuickReorderOrderItemRecord['product']>,
  variant: QuickReorderOrderItemRecord['variant'],
  rawSelectedOptions: QuickReorderOrderItemRecord['selectedOptions'],
): {
  valid: boolean;
  optionIds: string[];
  options: Array<{
    id: string;
    name: string;
    nameAr: string | null;
    priceAdded: number;
  }>;
} {
  const groups: QuickReorderOptionGroupRecord[] = [
    ...(product.optionGroups ?? []),
    ...(variant?.optionGroups ?? []),
  ];

  const activeOptionMap = new Map<
    string,
    { id: string; name: string; nameAr: string | null; priceAdded: number; groupId: string }
  >();
  for (const g of groups) {
    for (const o of g.options ?? []) {
      if (o.isActive === false) continue;
      activeOptionMap.set(o.id, {
        id: o.id,
        name: o.name,
        nameAr: o.nameAr ?? null,
        priceAdded: Math.round(Number(o.priceAdded ?? 0)),
        groupId: g.id,
      });
    }
  }

  const pickedIds = new Set<string>();
  const resolvedOptions: Array<{
    id: string;
    name: string;
    nameAr: string | null;
    priceAdded: number;
  }> = [];

  for (const so of rawSelectedOptions ?? []) {
    const id = so.optionId ?? so.option?.id ?? null;
    if (!id) {
      // Previously selected option row was unlinked / deleted -> do not silently drop it
      return { valid: false, optionIds: [], options: [] };
    }
    if (so.option && so.option.isActive === false) {
      return { valid: false, optionIds: [], options: [] };
    }
    const activeOpt = activeOptionMap.get(id);
    if (!activeOpt) {
      return { valid: false, optionIds: [], options: [] };
    }
    if (!pickedIds.has(id)) {
      pickedIds.add(id);
      resolvedOptions.push({
        id: activeOpt.id,
        name: activeOpt.name,
        nameAr: activeOpt.nameAr,
        priceAdded: activeOpt.priceAdded,
      });
    }
  }

  const picksByGroup = new Map<string, number>();
  for (const g of groups) {
    picksByGroup.set(g.id, 0);
  }
  for (const id of pickedIds) {
    const opt = activeOptionMap.get(id);
    if (opt) {
      picksByGroup.set(opt.groupId, (picksByGroup.get(opt.groupId) ?? 0) + 1);
    }
  }

  for (const g of groups) {
    const count = picksByGroup.get(g.id) ?? 0;
    const minimum = g.isRequired ? Math.max(1, g.minSelect) : g.minSelect;
    if (count < minimum || count > g.maxSelect) {
      return { valid: false, optionIds: [], options: [] };
    }
  }

  const sortedIds = [...pickedIds].sort();
  resolvedOptions.sort((a, b) => a.id.localeCompare(b.id));
  return { valid: true, optionIds: sortedIds, options: resolvedOptions };
}

/**
 * Computes live customer-facing unit price and compare/original price using
 * the exact same rules as CartService.formatCart (active offers, variant
 * discount ratio, strip division, and option add-ons).
 */
function computeLiveUnitPricing(
  product: NonNullable<QuickReorderOrderItemRecord['product']>,
  variant: QuickReorderOrderItemRecord['variant'],
  selectedUnit: string,
  options: Array<{ priceAdded: number }>,
  now: Date,
): { unitPrice: number; originalPrice: number | null } {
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
    Number(productActiveOffer.originalPrice) > Number(productActiveOffer.offerPrice)
      ? (Number(productActiveOffer.originalPrice) -
          Number(productActiveOffer.offerPrice)) /
        Number(productActiveOffer.originalPrice)
      : 0;

  let basePrice = 0;
  let originalBasePrice = 0;

  if (variant) {
    const vBase = Number(variant.basePrice ?? 0);
    const vCompare = variant.comparePrice ? Number(variant.comparePrice) : null;
    const vOriginal = vCompare && vCompare > vBase ? vCompare : vBase;
    const variantOffer = activeOffers.find((o) => o.variantId === variant.id);

    if (variantOffer) {
      basePrice = Number(variantOffer.offerPrice);
      originalBasePrice = variantOffer.originalPrice
        ? Number(variantOffer.originalPrice)
        : vOriginal;
    } else if (discountRatio > 0) {
      basePrice = Math.max(0, Math.round(vBase * (1 - discountRatio)));
      originalBasePrice = vOriginal;
    } else if (vCompare && vCompare > vBase) {
      basePrice = vBase;
      originalBasePrice = vCompare;
    } else {
      basePrice = vBase;
      originalBasePrice = vBase;
    }
  } else {
    const pBase = Number(product.basePrice ?? 0);
    const pCompare = product.comparePrice ? Number(product.comparePrice) : null;

    if (productActiveOffer) {
      basePrice = Number(productActiveOffer.offerPrice);
      originalBasePrice = productActiveOffer.originalPrice
        ? Number(productActiveOffer.originalPrice)
        : pCompare && pCompare > basePrice
          ? pCompare
          : pBase;
    } else if (pCompare && pCompare > pBase) {
      basePrice = pBase;
      originalBasePrice = pCompare;
    } else {
      basePrice = pBase;
      originalBasePrice = pBase;
    }
  }

  const isStrip =
    selectedUnit === 'strip' &&
    product.sellByStrip === true &&
    Number(product.stripsPerPackage ?? 0) >= 2;
  const stripDivider = isStrip ? Number(product.stripsPerPackage) : 1;

  const optionsTotal = options.reduce(
    (sum, o) => sum + Math.round(Number(o.priceAdded ?? 0)),
    0,
  );

  const unitBasePrice = Math.round(basePrice / stripDivider);
  const unitPrice = unitBasePrice + optionsTotal;
  const originalPrice =
    originalBasePrice > basePrice
      ? Math.round(originalBasePrice / stripDivider) + optionsTotal
      : null;

  return { unitPrice, originalPrice };
}

/**
 * Aggregates, validates, prices, and ranks a customer's past delivered order
 * items into a deduplicated Quick Reorder list ready for 1-tap cart additions.
 */
export function buildQuickReorderItems(
  records: QuickReorderOrderItemRecord[],
  options?: { limit?: number; now?: Date },
): QuickReorderItemDto[] {
  const limit = Math.max(1, Math.min(20, Math.floor(options?.limit ?? 12)));
  const now = options?.now ?? new Date();

  const grouped = new Map<
    string,
    {
      item: QuickReorderItemDto;
      orderIds: Set<string>;
      lastOrderedMs: number;
    }
  >();

  for (const rec of records) {
    const product = rec.product;
    if (!product || !product.isActive || product.deletedAt) continue;

    const vendor = product.vendor;
    if (!vendor || vendor.deletedAt) continue;

    const variant = rec.variant ?? null;
    if (rec.variantId) {
      if (!variant || !variant.isActive) continue;
    } else if (product.hasVariants) {
      continue;
    }

    const selectedUnit = rec.selectedUnit === 'strip' ? 'strip' : 'package';
    if (
      selectedUnit === 'strip' &&
      (!product.sellByStrip || Number(product.stripsPerPackage ?? 0) < 2)
    ) {
      continue;
    }

    // Live stock check matching CartService
    if (variant) {
      if (variant.tracksStock && variant.stock != null) {
        const isStripProduct =
          Boolean(product.sellByStrip) && Number(product.stripsPerPackage ?? 0) >= 2;
        const effectiveStock = isStripProduct
          ? Number(variant.stock) * Number(product.stripsPerPackage)
          : Number(variant.stock);
        if (effectiveStock < 1) continue;
      }
    } else if (product.tracksStock && product.stock != null) {
      const isStripProduct =
        Boolean(product.sellByStrip) && Number(product.stripsPerPackage ?? 0) >= 2;
      const effectiveStock = isStripProduct
        ? Number(product.stock) * Number(product.stripsPerPackage)
        : Number(product.stock);
      if (effectiveStock < 1) continue;
    }

    const validatedOptions = areOptionsValidForQuickAdd(
      product,
      variant,
      rec.selectedOptions,
    );
    if (!validatedOptions.valid) continue;

    const dedupKey = [
      vendor.id,
      product.id,
      variant?.id ?? '',
      selectedUnit,
      validatedOptions.optionIds.join(','),
    ].join('|');

    const orderedAt = new Date(rec.order.createdAt);
    const orderedMs = Number.isFinite(orderedAt.getTime())
      ? orderedAt.getTime()
      : 0;

    const existing = grouped.get(dedupKey);
    if (existing) {
      existing.orderIds.add(rec.order.id);
      existing.item.orderCount = existing.orderIds.size;
      if (orderedMs > existing.lastOrderedMs) {
        existing.lastOrderedMs = orderedMs;
        existing.item.lastOrderedAt = orderedAt.toISOString();
      }
      continue;
    }

    const { unitPrice, originalPrice } = computeLiveUnitPricing(
      product,
      variant,
      selectedUnit,
      validatedOptions.options,
      now,
    );
    const vendorAvailability = isVendorEffectivelyOpen(vendor, now);

    const imageUrl =
      (variant?.imageUrl && variant.imageUrl.trim().length > 0
        ? variant.imageUrl
        : product.imageUrl) ?? null;

    grouped.set(dedupKey, {
      orderIds: new Set([rec.order.id]),
      lastOrderedMs: orderedMs,
      item: {
        key: dedupKey,
        productId: product.id,
        productName: product.name,
        productNameAr: product.nameAr ?? null,
        variantId: variant?.id ?? null,
        variantName: variant?.name ?? null,
        variantNameAr: variant?.nameAr ?? null,
        selectedUnit,
        optionIds: validatedOptions.optionIds,
        options: validatedOptions.options,
        imageUrl,
        unitPrice,
        originalPrice,
        vendorId: vendor.id,
        vendorName: vendor.storeName,
        vendorNameAr: vendor.storeNameAr ?? null,
        vendorLogo: vendor.logo ?? null,
        vendorStatus: vendorAvailability.status,
        isVendorOpen: vendorAvailability.isOpen,
        orderCount: 1,
        lastOrderedAt: orderedAt.toISOString(),
      },
    });
  }

  return Array.from(grouped.values())
    .sort((a, b) => {
      // Open stores first so customers can reorder immediately
      if (a.item.isVendorOpen !== b.item.isVendorOpen) {
        return a.item.isVendorOpen ? -1 : 1;
      }
      // Habitual frequency next
      if (a.item.orderCount !== b.item.orderCount) {
        return b.item.orderCount - a.item.orderCount;
      }
      // Most recently ordered as tie-breaker
      return b.lastOrderedMs - a.lastOrderedMs;
    })
    .slice(0, limit)
    .map((entry) => entry.item);
}
