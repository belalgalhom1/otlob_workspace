import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
  Optional,
} from '@nestjs/common';
import { PrismaService } from '../../infrastructure/prisma/prisma.service';
import { PlatformSettingsService } from '../platform-settings/platform-settings.service';
import {
  AddCartItemDto,
  AddChatOfferToCartDto,
  UpdateCartItemDto,
} from './dto/cart.dto';
import {
  Prisma,
  MessageType,
  ProductBranchAvailabilityMode,
  Role,
} from '@prisma/client';
import { CartErrors } from 'src/common/constants/response.constants';
import {
  CustomerErrors,
  ProductErrors,
  OrderErrors,
  ChatErrors,
} from 'src/common/constants/response.constants';

import { createHash } from 'crypto';

type CartProduct = Prisma.ProductGetPayload<{
  include: {
    variants: {
      where: { isActive: true };
      include: {
        optionGroups: {
          include: { options: { where: { isActive: true } } };
        };
      };
    };
    optionGroups: {
      include: { options: { where: { isActive: true } } };
    };
  };
}>;

type CartItemInclude = {
  id: string;
  productId: string | null;
  variantId: string | null;
  quantity: number;
  selectedUnit: string;
  specialRequest: string | null;
  customName: string | null;
  customPrice: number | null;
  customImageUrl: string | null;
  optionHash?: string | null;
  product: {
    id?: string;
    basePrice: number;
    comparePrice?: number | null;
    name: string | null;
    nameAr?: string | null;
    isActive: boolean;
    sellByStrip: boolean;
    stripsPerPackage: number | null;
    stock: number | null;
    tracksStock: boolean;
    imageUrl: string | null;
    hasVariants: boolean;
    offers?: {
      id?: string;
      variantId?: string | null;
      offerPrice: number;
      originalPrice?: number | null;
      isActive: boolean;
      startDate: Date | null;
      endDate: Date | null;
    }[];
  } | null;
  variant: {
    id?: string;
    basePrice: number;
    comparePrice?: number | null;
    name: string | null;
    nameAr?: string | null;
    imageUrl?: string | null;
    isActive: boolean;
    stock: number | null;
    tracksStock: boolean;
  } | null;
  selectedOptions: {
    option: {
      id: string;
      name: string;
      nameAr: string | null;
      priceAdded: number;
      group?: { id: string; name: string } | null;
    };
  }[];
};

type CartInclude = {
  id: string;
  vendorId: string;
  items: CartItemInclude[];
  vendor: { isContracted: boolean; commissionRate: number | null } | null;
};

@Injectable()
export class CartService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional() private readonly platformSettings?: PlatformSettingsService,
  ) {}

  private async getDefaultCommissionRate(): Promise<number> {
    if (!this.platformSettings) return 10;
    const settings = await this.platformSettings.getSettings();
    return Number(settings?.defaultCommissionRate ?? 10);
  }

  // ─── Get or create cart for vendor ────────────────────────────────────────

  async getCart(userId: string, vendorId: string) {
    const customer = await this.getCustomer(userId);

    const [cart, defaultCommissionRate] = await Promise.all([
      this.prisma.cart.findUnique({
        where: { customerId_vendorId: { customerId: customer.id, vendorId } },
        include: this.cartIncludes(),
      }),
      this.getDefaultCommissionRate(),
    ]);

    if (!cart) {
      return this.buildEmptyCart(vendorId);
    }

    return this.formatCart(cart, defaultCommissionRate);
  }

  // ─── Get all carts for the customer (one per vendor) ──────────────────────

  async getMyCarts(userId: string) {
    const customer = await this.getCustomer(userId);

    const [carts, defaultCommissionRate] = await Promise.all([
      this.prisma.cart.findMany({
        where: { customerId: customer.id },
        include: this.cartIncludes(),
        orderBy: { updatedAt: 'desc' },
      }),
      this.getDefaultCommissionRate(),
    ]);

    return carts.map((c) => this.formatCart(c, defaultCommissionRate));
  }

  // ─── Add item to cart ─────────────────────────────────────────────────────

  async addItem(userId: string, vendorId: string, dto: AddCartItemDto) {
    const customer = await this.getCustomer(userId);

    if (!customer.canOrder) {
      throw new ForbiddenException(CustomerErrors.CANNOT_ORDER);
    }

    const selectedUnit = dto.selectedUnit ?? 'package';

    let customPrice: number | null = null;
    let customName: string | null = null;
    let customImageUrl: string | null = null;
    let offerSpecialRequest: string | null = null;
    let finalProductId: string | null = dto.productId ?? null;
    let maxOfferQuantity: number | null = null;

    if (dto.offerMessageId) {
      const message = await this.prisma.message.findUnique({
        where: { id: dto.offerMessageId },
        include: {
          sender: { select: { id: true, role: true } },
          conversation: { include: { participants: true } },
        },
      });

      const isAuthorizedSender =
        message?.sender?.role === Role.VENDOR_MEMBER ||
        message?.sender?.role === Role.ADMIN ||
        message?.sender?.role === Role.SUPER_ADMIN;

      if (
        !message ||
        message.deletedAt ||
        message.type !== MessageType.PRODUCT ||
        message.conversation.vendorId !== vendorId ||
        !isAuthorizedSender
      ) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }

      const isParticipant = message.conversation.participants.some(
        (p) => p.userId === userId,
      );
      if (!isParticipant) {
        throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
      }

      // Chat metadata is untrusted input: validate shape, freshness, redemption
      // state, and quantity bounds before anything touches the cart.
      const meta = (message.metadata ?? {}) as Record<string, any>;
      if (meta.redeemedOrderId || meta.redeemedAt) {
        throw new BadRequestException(CartErrors.OFFER_ALREADY_REDEEMED);
      }

      const OFFER_MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000;
      if (
        message.createdAt &&
        Date.now() - new Date(message.createdAt).getTime() > OFFER_MAX_AGE_MS
      ) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }

      const metaProduct = meta?.product as Record<string, any> | undefined;
      if (
        metaProduct?.expiresAt &&
        new Date(String(metaProduct.expiresAt)).getTime() <= Date.now()
      ) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }

      const metaPrice = Number(metaProduct?.price);
      const rawMetaName =
        typeof metaProduct?.name === 'string' && metaProduct.name.trim()
          ? metaProduct.name.trim()
          : typeof metaProduct?.nameAr === 'string' && metaProduct.nameAr.trim()
            ? metaProduct.nameAr.trim()
            : metaProduct?.isCustomTotal === true ||
                meta?.isCustomTotal === true
              ? 'إجمالي الطلب'
              : '';
      if (
        !metaProduct ||
        rawMetaName.length === 0 ||
        rawMetaName.length > 200 ||
        !Number.isInteger(metaPrice) ||
        metaPrice < 0 ||
        metaPrice > 10_000_000
      ) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }

      const configuredOfferQty = Number(
        metaProduct.maxQuantity ?? metaProduct.quantity,
      );
      maxOfferQuantity =
        Number.isInteger(configuredOfferQty) && configuredOfferQty >= 1
          ? Math.min(99, configuredOfferQty)
          : 1;
      if ((dto.quantity ?? 1) > maxOfferQuantity) {
        throw new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED);
      }

      customPrice = metaPrice;
      customName = rawMetaName;
      const rawImage =
        typeof metaProduct.imageUrl === 'string' && metaProduct.imageUrl.trim()
          ? metaProduct.imageUrl.trim()
          : typeof metaProduct.image === 'string' && metaProduct.image.trim()
            ? metaProduct.image.trim()
            : null;
      customImageUrl = rawImage ? rawImage.slice(0, 500) : null;
      const offerProductId =
        typeof metaProduct.productId === 'string' &&
        metaProduct.productId.trim()
          ? metaProduct.productId.trim()
          : typeof metaProduct.id === 'string' && metaProduct.id.trim()
            ? metaProduct.id.trim()
            : null;
      if (dto.productId && dto.productId !== offerProductId) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }
      finalProductId = offerProductId;

      if (!dto.specialRequest?.trim()) {
        const rawOfferNotes =
          typeof metaProduct.descriptionAr === 'string' &&
          metaProduct.descriptionAr.trim()
            ? metaProduct.descriptionAr.trim()
            : typeof metaProduct.description === 'string' &&
                metaProduct.description.trim()
              ? metaProduct.description.trim()
              : null;
        if (rawOfferNotes) {
          offerSpecialRequest = rawOfferNotes.slice(0, 500);
        }
      }
    }

    if (!finalProductId && !dto.offerMessageId) {
      throw new BadRequestException(OrderErrors.PRODUCT_ID_REQUIRED);
    }

    // Pure-custom lines (no catalog product) accept no variant/options:
    // option rows would otherwise attach orphan charges and variant stock
    // would be checked against the wrong line at checkout.
    if (!finalProductId) {
      if (dto.variantId) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
      if (dto.optionIds?.length) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
    }

    let product: CartProduct | null = null;

    if (finalProductId) {
      product = await this.prisma.product.findFirst({
        where: {
          id: finalProductId,
          vendorId,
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
        },
      });

      if (!product) throw new NotFoundException(ProductErrors.NOT_FOUND);

      // Validate variant if provided
      if (dto.variantId) {
        const variant = product.variants.find((v) => v.id === dto.variantId);
        if (!variant)
          throw new NotFoundException(ProductErrors.VARIANT_NOT_FOUND);
      } else if (product.hasVariants) {
        throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
      }

      // Always validate (even with no options): required groups must fail
      // closed instead of silently passing.
      if (finalProductId && product) {
        this.validateOptions(product, dto.optionIds ?? [], dto.variantId);
      }
    }

    if (
      selectedUnit === 'strip' &&
      (!product?.sellByStrip || Number(product?.stripsPerPackage ?? 0) < 2)
    ) {
      throw new BadRequestException(CartErrors.INVALID_OPTION);
    }

    const uniqueOptionIds = dto.optionIds
      ? [...new Set(dto.optionIds)]
      : undefined;

    const rawOptionHash = uniqueOptionIds?.length
      ? createHash('sha256')
          .update((dto.variantId ?? '') + [...uniqueOptionIds].sort().join(','))
          .digest('hex')
      : null;
    const optionHash = dto.offerMessageId
      ? `offer:${dto.offerMessageId}${rawOptionHash ? `:${rawOptionHash}` : ''}`
      : rawOptionHash;

    await this.prisma.$transaction(async (tx) => {
      // Upsert cart
      const cart = await tx.cart.upsert({
        where: { customerId_vendorId: { customerId: customer.id, vendorId } },
        create: { customerId: customer.id, vendorId },
        update: { updatedAt: new Date() },
      });

      // Find existing item manually: merge key must include the variant,
      // otherwise two variants with colliding hashes would merge.
      let existingItem: any = null;
      if (finalProductId) {
        existingItem = await tx.cartItem.findFirst({
          where: {
            cartId: cart.id,
            productId: finalProductId,
            variantId: dto.variantId ?? null,
            optionHash: optionHash ?? '',
            selectedUnit,
            customPrice: customPrice ?? null, // Match custom price exactly to avoid grouping custom offers with regular ones
          },
        });
      } else {
        // Pure custom product
        existingItem = await tx.cartItem.findFirst({
          where: {
            cartId: cart.id,
            productId: null,
            customName: customName,
            customPrice: customPrice ?? null,
            ...(optionHash ? { optionHash } : {}),
          },
        });
      }

      if (existingItem) {
        const incrementBy = dto.quantity ?? 1;
        if (
          maxOfferQuantity !== null &&
          existingItem.quantity + incrementBy > maxOfferQuantity
        ) {
          throw new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED);
        }
        if (existingItem.quantity + incrementBy > 99) {
          throw new BadRequestException(CartErrors.NOT_ENOUGH_STOCK);
        }
        await tx.cartItem.update({
          where: { id: existingItem.id },
          data: {
            quantity: { increment: incrementBy },
            specialRequest:
              dto.specialRequest ?? offerSpecialRequest ?? undefined,
            updatedAt: new Date(),
          },
        });
      } else {
        try {
          await tx.cartItem.create({
            data: {
              cartId: cart.id,
              productId: finalProductId,
              variantId: dto.variantId ?? null,
              customName,
              customPrice,
              customImageUrl,
              quantity: dto.quantity ?? 1,
              selectedUnit,
              specialRequest: dto.specialRequest ?? offerSpecialRequest ?? null,
              optionHash: optionHash ?? '',
              selectedOptions: {
                create: (uniqueOptionIds ?? []).map((optionId) => ({
                  optionId,
                })),
              },
            },
          });
        } catch (e: any) {
          // Lost a concurrent insert race against the merge unique index:
          // the other request created the line, so merge into it instead.
          if (
            e instanceof Prisma.PrismaClientKnownRequestError &&
            e.code === 'P2002'
          ) {
            const winner = finalProductId
              ? await tx.cartItem.findFirst({
                  where: {
                    cartId: cart.id,
                    productId: finalProductId,
                    variantId: dto.variantId ?? null,
                    optionHash: optionHash ?? '',
                    selectedUnit,
                    customPrice: customPrice ?? null,
                  },
                })
              : await tx.cartItem.findFirst({
                  where: {
                    cartId: cart.id,
                    productId: null,
                    customName,
                    customPrice: customPrice ?? null,
                  },
                });
            if (winner) {
              const incrementBy = dto.quantity ?? 1;
              if (
                maxOfferQuantity !== null &&
                winner.quantity + incrementBy > maxOfferQuantity
              ) {
                throw new BadRequestException(
                  CartErrors.OFFER_QUANTITY_EXCEEDED,
                );
              }
              if (winner.quantity + incrementBy > 99) {
                throw new BadRequestException(CartErrors.NOT_ENOUGH_STOCK);
              }
              await tx.cartItem.update({
                where: { id: winner.id },
                data: {
                  quantity: { increment: incrementBy },
                  specialRequest:
                    dto.specialRequest ?? offerSpecialRequest ?? undefined,
                  updatedAt: new Date(),
                },
              });
            } else {
              throw e;
            }
          } else {
            throw e;
          }
        }
      }
    });

    return this.getCart(userId, vendorId);
  }

  // ─── Add all items from a chat offer message (single or multi-item) ───────

  async addOfferToCart(
    userId: string,
    vendorId: string,
    dto: AddChatOfferToCartDto,
  ) {
    const customer = await this.getCustomer(userId);
    if (!customer.canOrder) {
      throw new ForbiddenException(CustomerErrors.CANNOT_ORDER);
    }

    const offerMessageId = dto.offerMessageId?.trim();
    if (!offerMessageId) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    const message = await this.prisma.message.findUnique({
      where: { id: offerMessageId },
      include: {
        sender: { select: { id: true, role: true } },
        conversation: { include: { participants: true } },
      },
    });

    const isAuthorizedSender =
      message?.sender?.role === Role.VENDOR_MEMBER ||
      message?.sender?.role === Role.ADMIN ||
      message?.sender?.role === Role.SUPER_ADMIN;

    if (
      !message ||
      message.deletedAt ||
      message.type !== MessageType.PRODUCT ||
      !isAuthorizedSender
    ) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    if (message.conversation.vendorId) {
      if (message.conversation.vendorId !== vendorId) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }
    } else if (message.conversation.orderId) {
      const fulfillment = await this.prisma.orderVendorFulfillment.findFirst({
        where: { orderId: message.conversation.orderId, vendorId },
        select: { id: true },
      });
      if (!fulfillment) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }
    } else {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    const isParticipant = message.conversation.participants.some(
      (p) => p.userId === userId,
    );
    if (!isParticipant) {
      throw new ForbiddenException(ChatErrors.NOT_A_PARTICIPANT);
    }

    const meta = (message.metadata ?? {}) as Record<string, any>;
    if (meta.redeemedOrderId || meta.redeemedAt) {
      throw new BadRequestException(CartErrors.OFFER_ALREADY_REDEEMED);
    }

    const OFFER_MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000;
    if (
      message.createdAt &&
      Date.now() - new Date(message.createdAt).getTime() > OFFER_MAX_AGE_MS
    ) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    if (
      meta?.expiresAt &&
      new Date(String(meta.expiresAt)).getTime() <= Date.now()
    ) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }
    if (
      meta?.product?.expiresAt &&
      new Date(String(meta.product.expiresAt)).getTime() <= Date.now()
    ) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    const rawEntries: Array<Record<string, any>> =
      Array.isArray(meta.items) && meta.items.length > 0
        ? meta.items
        : meta.product
          ? [meta.product]
          : [];

    if (rawEntries.length === 0 || rawEntries.length > 30) {
      throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
    }

    const isMultiEntry = Array.isArray(meta.items) && meta.items.length > 0;
    const preparedLines: Array<{
      productId: string | null;
      variantId: string | null;
      customName: string;
      customPrice: number;
      customImageUrl: string | null;
      quantity: number;
      selectedUnit: 'package' | 'strip';
      specialRequest: string | null;
      optionIds: string[];
      optionHash: string;
    }> = [];

    for (let idx = 0; idx < rawEntries.length; idx++) {
      const entry = rawEntries[idx];
      const metaPrice = Number(entry?.price);
      const rawName =
        typeof entry?.name === 'string' && entry.name.trim()
          ? entry.name.trim()
          : typeof entry?.nameAr === 'string' && entry.nameAr.trim()
            ? entry.nameAr.trim()
            : entry?.isCustomTotal === true || meta?.isCustomTotal === true
              ? 'إجمالي الطلب'
              : '';
      const rawQty = Number(entry?.quantity ?? entry?.maxQuantity ?? 1);
      const quantity =
        Number.isInteger(rawQty) && rawQty >= 1 ? Math.min(99, rawQty) : 1;
      const selectedUnit: 'package' | 'strip' =
        entry?.selectedUnit === 'strip' ? 'strip' : 'package';

      if (
        !entry ||
        rawName.length === 0 ||
        rawName.length > 200 ||
        !Number.isInteger(metaPrice) ||
        metaPrice < 0 ||
        metaPrice > 10_000_000
      ) {
        throw new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE);
      }

      const productId =
        typeof entry.productId === 'string' && entry.productId.trim()
          ? entry.productId.trim()
          : typeof entry.id === 'string' && entry.id.trim()
            ? entry.id.trim()
            : null;
      const variantId =
        typeof entry.variantId === 'string' && entry.variantId.trim()
          ? entry.variantId.trim()
          : null;
      const optionIds = Array.isArray(entry.optionIds)
        ? Array.from(
            new Set(
              entry.optionIds.filter(
                (o: unknown): o is string =>
                  typeof o === 'string' && o.trim().length > 0,
              ),
            ),
          )
        : [];

      if (!productId && (variantId || optionIds.length > 0)) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }

      if (productId) {
        const product = await this.prisma.product.findFirst({
          where: {
            id: productId,
            vendorId,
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
          },
        });
        if (!product) {
          throw new NotFoundException(ProductErrors.NOT_FOUND);
        }
        if (variantId) {
          const matched = product.variants.find((v) => v.id === variantId);
          if (!matched) {
            throw new NotFoundException(ProductErrors.VARIANT_NOT_FOUND);
          }
        } else if (product.hasVariants) {
          throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
        }
        this.validateOptions(product, optionIds, variantId ?? undefined);
        if (
          selectedUnit === 'strip' &&
          (!product.sellByStrip || Number(product.stripsPerPackage ?? 0) < 2)
        ) {
          throw new BadRequestException(CartErrors.INVALID_OPTION);
        }
      }

      const rawImage =
        typeof entry.imageUrl === 'string' && entry.imageUrl.trim()
          ? entry.imageUrl.trim()
          : typeof entry.image === 'string' && entry.image.trim()
            ? entry.image.trim()
            : null;
      const rawNotes =
        typeof entry.descriptionAr === 'string' && entry.descriptionAr.trim()
          ? entry.descriptionAr.trim()
          : typeof entry.description === 'string' && entry.description.trim()
            ? entry.description.trim()
            : typeof meta.notes === 'string' && meta.notes.trim() && idx === 0
              ? meta.notes.trim()
              : null;

      const optionHash = isMultiEntry
        ? `offer:${offerMessageId}:i:${idx}`
        : `offer:${offerMessageId}`;

      preparedLines.push({
        productId,
        variantId,
        customName: rawName,
        customPrice: metaPrice,
        customImageUrl: rawImage ? rawImage.slice(0, 500) : null,
        quantity,
        selectedUnit,
        specialRequest: rawNotes ? rawNotes.slice(0, 500) : null,
        optionIds,
        optionHash,
      });
    }

    await this.prisma.$transaction(async (tx) => {
      const cart = await tx.cart.upsert({
        where: { customerId_vendorId: { customerId: customer.id, vendorId } },
        create: { customerId: customer.id, vendorId },
        update: { updatedAt: new Date() },
      });

      // Idempotency: replace any previously added lines from this exact offer message.
      await tx.cartItem.deleteMany({
        where: {
          cartId: cart.id,
          OR: [
            { optionHash: `offer:${offerMessageId}` },
            { optionHash: { startsWith: `offer:${offerMessageId}:` } },
          ],
        },
      });

      const seenCustomKeys = new Set<string>();
      for (let i = 0; i < preparedLines.length; i++) {
        const line = preparedLines[i];
        let safeCustomName = line.customName;
        if (!line.productId) {
          const baseKey = `${safeCustomName}::${line.customPrice}`;
          if (seenCustomKeys.has(baseKey)) {
            safeCustomName = `${safeCustomName} (#${i + 1})`.slice(0, 200);
          }
          seenCustomKeys.add(`${safeCustomName}::${line.customPrice}`);
        }
        await tx.cartItem.create({
          data: {
            cartId: cart.id,
            productId: line.productId,
            variantId: line.variantId,
            customName: safeCustomName,
            customPrice: line.customPrice,
            customImageUrl: line.customImageUrl,
            quantity: line.quantity,
            selectedUnit: line.selectedUnit,
            specialRequest: line.specialRequest,
            optionHash: line.optionHash,
            selectedOptions:
              line.optionIds.length > 0
                ? {
                    create: line.optionIds.map((optionId) => ({ optionId })),
                  }
                : undefined,
          },
        });
      }
    });

    return this.getCart(userId, vendorId);
  }

  // ─── Update cart item ─────────────────────────────────────────────────────

  async updateItem(
    userId: string,
    vendorId: string,
    cartItemId: string,
    dto: UpdateCartItemDto,
  ) {
    const customer = await this.getCustomer(userId);
    const cartItem = await this.assertCartItemOwnership(
      customer.id,
      vendorId,
      cartItemId,
    );

    const existingOfferMessageId = this.extractOfferMessageId(
      cartItem.optionHash,
    );
    if (cartItem.customPrice !== null || existingOfferMessageId) {
      if (dto.optionIds !== undefined || dto.selectedUnit !== undefined) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
      let allowedOfferQty = 1;
      if (
        existingOfferMessageId &&
        typeof this.prisma.message?.findUnique === 'function'
      ) {
        const offerMsg = await this.prisma.message.findUnique({
          where: { id: existingOfferMessageId },
          select: { metadata: true, deletedAt: true },
        });
        const meta = (offerMsg?.metadata ?? {}) as Record<string, any>;
        if (!offerMsg || offerMsg.deletedAt || meta.redeemedOrderId || meta.redeemedAt) {
          throw new BadRequestException(CartErrors.OFFER_ALREADY_REDEEMED);
        }
        const itemIndex = this.extractOfferItemIndex(cartItem.optionHash);
        allowedOfferQty = this.resolveOfferItemMaxQuantity(meta, itemIndex);
      }
      if (dto.quantity > allowedOfferQty) {
        throw new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED);
      }
    }

    // updateItem previously wrote quantity/options/unit with zero validation.
    // Re-resolve the catalog row (vendor-scoped, active-only) and validate
    // the resulting option set exactly like addItem does.
    if (cartItem.productId) {
      const product = await this.prisma.product.findFirst({
        where: {
          id: cartItem.productId,
          vendorId,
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
        },
      });
      if (!product)
        throw new BadRequestException(CartErrors.PRODUCT_UNAVAILABLE);

      if (cartItem.variantId) {
        const activeVariant = product.variants.find(
          (v) => v.id === cartItem.variantId,
        );
        if (!activeVariant) {
          throw new BadRequestException(CartErrors.VARIANT_UNAVAILABLE);
        }
      } else if (product.hasVariants) {
        throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
      }

      const mergedOptionIds =
        dto.optionIds !== undefined
          ? dto.optionIds
          : (
              await this.prisma.cartItemOption.findMany({
                where: { cartItemId },
                select: { optionId: true },
              })
            ).map((o) => o.optionId);

      this.validateOptions(
        product,
        mergedOptionIds,
        cartItem.variantId ?? undefined,
      );

      if (
        dto.selectedUnit === 'strip' &&
        (!product.sellByStrip || Number(product.stripsPerPackage ?? 0) < 2)
      ) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
    } else {
      if (dto.optionIds?.length || dto.selectedUnit === 'strip') {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
    }

    const uniqueUpdateOptionIds =
      dto.optionIds !== undefined ? [...new Set(dto.optionIds)] : undefined;

    await this.prisma.$transaction(async (tx) => {
      const newOptionHash =
        uniqueUpdateOptionIds !== undefined
          ? uniqueUpdateOptionIds.length
            ? createHash('sha256')
                .update(
                  (cartItem.variantId ?? '') +
                    [...uniqueUpdateOptionIds].sort().join(','),
                )
                .digest('hex')
            : ''
          : (cartItem.optionHash ?? '');
      const newSelectedUnit = dto.selectedUnit ?? cartItem.selectedUnit;
      const newQuantity = dto.quantity ?? cartItem.quantity;

      if (
        (dto.optionIds !== undefined || dto.selectedUnit !== undefined) &&
        cartItem.productId
      ) {
        const duplicateItem = await tx.cartItem.findFirst({
          where: {
            id: { not: cartItemId },
            cartId: cartItem.cartId,
            productId: cartItem.productId,
            variantId: cartItem.variantId ?? null,
            optionHash: newOptionHash,
            selectedUnit: newSelectedUnit,
            customPrice: cartItem.customPrice ?? null,
          },
        });

        if (duplicateItem) {
          if (duplicateItem.quantity + newQuantity > 99) {
            throw new BadRequestException(CartErrors.NOT_ENOUGH_STOCK);
          }
          await tx.cartItem.update({
            where: { id: duplicateItem.id },
            data: {
              quantity: { increment: newQuantity },
              specialRequest:
                dto.specialRequest ?? duplicateItem.specialRequest,
              updatedAt: new Date(),
            },
          });
          await tx.cartItem.delete({ where: { id: cartItemId } });
          await tx.cart.update({
            where: { id: cartItem.cartId },
            data: { updatedAt: new Date() },
          });
          return;
        }
      }

      await tx.cartItem.update({
        where: { id: cartItemId },
        data: {
          quantity: newQuantity,
          selectedUnit: newSelectedUnit,
          specialRequest: dto.specialRequest ?? cartItem.specialRequest,
          optionHash: newOptionHash,
          updatedAt: new Date(),
        },
      });

      if (uniqueUpdateOptionIds !== undefined) {
        // Replace all options
        await tx.cartItemOption.deleteMany({ where: { cartItemId } });

        if (uniqueUpdateOptionIds.length) {
          await tx.cartItemOption.createMany({
            data: uniqueUpdateOptionIds.map((optionId) => ({
              cartItemId,
              optionId,
            })),
          });
        }
      }

      await tx.cart.update({
        where: { id: cartItem.cartId },
        data: { updatedAt: new Date() },
      });
    });

    return this.getCart(userId, vendorId);
  }

  // ─── Remove cart item ─────────────────────────────────────────────────────

  async removeItem(userId: string, vendorId: string, cartItemId: string) {
    const customer = await this.getCustomer(userId);
    const cartItem = await this.assertCartItemOwnership(
      customer.id,
      vendorId,
      cartItemId,
    );

    const cleared = await this.prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT 1 FROM carts WHERE id = ${cartItem.cartId} FOR UPDATE`;
      await tx.cartItem.deleteMany({ where: { id: cartItemId } });

      const remaining = await tx.cartItem.count({
        where: { cartId: cartItem.cartId },
      });

      if (remaining === 0) {
        await tx.cart.deleteMany({ where: { id: cartItem.cartId } });
        return true;
      }
      return false;
    });

    if (cleared) {
      return { cleared: true };
    }

    return this.getCart(userId, vendorId);
  }

  // ─── Clear entire cart ────────────────────────────────────────────────────

  async clearCart(userId: string, vendorId: string, beforeDate?: Date) {
    const customer = await this.getCustomer(userId);

    if (!beforeDate) {
      await this.prisma.cart.deleteMany({
        where: { customerId: customer.id, vendorId },
      });
      return { cleared: true };
    }

    const cart = await this.prisma.cart.findUnique({
      where: { customerId_vendorId: { customerId: customer.id, vendorId } },
      select: { id: true },
    });
    if (!cart) {
      return { cleared: true };
    }

    const runCleanup = async (client: any) => {
      await client.cartItem.deleteMany({
        where: {
          cartId: cart.id,
          updatedAt: { lte: beforeDate },
        },
      });
      const remaining = await client.cartItem.count({
        where: { cartId: cart.id },
      });
      if (remaining === 0) {
        await client.cart.deleteMany({ where: { id: cart.id } });
      }
    };

    if (typeof this.prisma.$transaction === 'function') {
      await this.prisma.$transaction((tx) => runCleanup(tx));
    } else {
      await runCleanup(this.prisma);
    }

    return { cleared: true };
  }

  // ─── Validate and snapshot cart for checkout ──────────────────────────────
  // Called by OrdersService — returns validated line items with current prices

  async validateForCheckout(userId: string, vendorId: string) {
    const customer = await this.getCustomer(userId);

    if (!customer.canOrder) {
      throw new ForbiddenException(CustomerErrors.CANNOT_ORDER);
    }

    const cart = await this.prisma.cart.findUnique({
      where: { customerId_vendorId: { customerId: customer.id, vendorId } },
      include: this.cartIncludes(),
    });

    if (!cart || cart.items.length === 0) {
      throw new BadRequestException(CartErrors.IS_EMPTY);
    }

    const defaultCommissionRate = await this.getDefaultCommissionRate();
    const formatted = this.formatCart(cart, defaultCommissionRate);

    const variantQuantities = new Map<string, number>();
    const productQuantities = new Map<string, number>();

    // First pass: aggregate quantities (normalized to strips when product sells by strip)
    for (const item of formatted.items) {
      const isStripProduct =
        Boolean(item.product?.sellByStrip) &&
        Number(item.product?.stripsPerPackage ?? 0) >= 2;
      const itemQty = isStripProduct
        ? item.selectedUnit === 'strip'
          ? item.quantity
          : item.quantity * Number(item.product.stripsPerPackage)
        : item.quantity;

      if (item.variantId) {
        variantQuantities.set(
          item.variantId,
          (variantQuantities.get(item.variantId) ?? 0) + itemQty,
        );
      } else if (item.productId) {
        productQuantities.set(
          item.productId,
          (productQuantities.get(item.productId) ?? 0) + itemQty,
        );
      }
    }

    // Second pass: Validate existence, active status, and aggregated stock.
    // Option groups are re-resolved fresh (batched) so deactivated options,
    // changed group rules, or a product that gained variants after add all
    // fail closed here — the single point where correctness is mandatory.
    const checkoutProductIds = [
      ...new Set(
        formatted.items
          .map((item) => item.productId)
          .filter((id): id is string => !!id),
      ),
    ];
    const checkoutProducts =
      checkoutProductIds.length > 0
        ? await this.prisma.product.findMany({
            where: { id: { in: checkoutProductIds } },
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
            },
          })
        : [];
    const checkoutProductById = new Map(checkoutProducts.map((p) => [p.id, p]));

    for (const item of formatted.items) {
      if (item.productId) {
        if (!item.product || !item.product.isActive) {
          throw new BadRequestException(CartErrors.PRODUCT_UNAVAILABLE);
        }
      } else if (!item.customName || item.customPrice == null) {
        throw new BadRequestException(CartErrors.PRODUCT_UNAVAILABLE);
      }

      if (
        item.offerMessageId &&
        typeof this.prisma.message?.findUnique === 'function'
      ) {
        const offerMsg = await this.prisma.message.findUnique({
          where: { id: item.offerMessageId },
          select: { metadata: true, deletedAt: true, createdAt: true },
        });
        const meta = (offerMsg?.metadata ?? {}) as Record<string, any>;
        if (
          !offerMsg ||
          offerMsg.deletedAt ||
          meta.redeemedOrderId ||
          meta.redeemedAt
        ) {
          throw new BadRequestException(CartErrors.OFFER_ALREADY_REDEEMED);
        }
        const maxQty = this.resolveOfferItemMaxQuantity(
          meta,
          item.offerItemIndex ?? null,
        );
        if (item.quantity > maxQty) {
          throw new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED);
        }
      }
      if (item.variantId && !item.variant?.isActive) {
        throw new BadRequestException(CartErrors.VARIANT_UNAVAILABLE);
      }

      if (item.productId) {
        const catalogProduct = checkoutProductById.get(item.productId);
        if (!catalogProduct) {
          throw new BadRequestException(CartErrors.PRODUCT_UNAVAILABLE);
        }
        if (!item.variantId && catalogProduct.hasVariants) {
          throw new BadRequestException(OrderErrors.VARIANT_SELECTION_REQUIRED);
        }
        this.validateOptions(
          catalogProduct,
          item.options.map((o) => o.id),
          item.variantId ?? undefined,
        );
      }

      if (item.variantId) {
        const variantQty = variantQuantities.get(item.variantId) ?? 0;
        if (item.variant?.tracksStock && item.variant.stock != null) {
          const isStripProduct =
            Boolean(item.product?.sellByStrip) &&
            Number(item.product?.stripsPerPackage ?? 0) >= 2;
          const effectiveVariantStock = isStripProduct
            ? Number(item.variant.stock) * Number(item.product.stripsPerPackage)
            : Number(item.variant.stock);
          if (effectiveVariantStock < variantQty) {
            throw new BadRequestException(CartErrors.NOT_ENOUGH_STOCK);
          }
        }
      } else {
        const productQty = productQuantities.get(item.productId!) ?? 0;
        if (item.product.tracksStock && item.product.stock != null) {
          const isStripProduct =
            Boolean(item.product.sellByStrip) &&
            Number(item.product.stripsPerPackage ?? 0) >= 2;
          const effectiveStock = isStripProduct
            ? Number(item.product.stock) * Number(item.product.stripsPerPackage)
            : Number(item.product.stock);
          if (effectiveStock < productQty) {
            throw new BadRequestException(CartErrors.NOT_ENOUGH_STOCK);
          }
        }
      }
    }

    return {
      customerId: customer.id,
      coinBalance: customer.coinBalance,
      cart: formatted,
    };
  }

  /**
   * A product is branch-available when it is either marked ALL or has an
   * explicit availability row for the branch that will fulfil the order.
   * Checkout resolves that branch from the delivery location, so this check
   * must run after branch resolution rather than inside cart validation.
   */
  async assertItemsAvailableAtBranch(
    items: Array<{ productId?: string | null }>,
    branchId: string,
  ) {
    const productIds = [
      ...new Set(
        items
          .map((item) => item.productId)
          .filter((id): id is string => Boolean(id)),
      ),
    ];
    if (productIds.length === 0) return;

    const unavailable = await this.prisma.product.findMany({
      where: {
        id: { in: productIds },
        OR: [
          {
            branchAvailabilityMode: ProductBranchAvailabilityMode.SPECIFIC,
            branchAvailability: { none: { branchId } },
          },
          {
            category: {
              branchAvailabilityMode: ProductBranchAvailabilityMode.SPECIFIC,
              branchAvailability: { none: { branchId } },
            },
          },
        ],
      },
      select: { id: true, name: true },
    });

    if (unavailable.length > 0) {
      throw new BadRequestException(
        OrderErrors.PRODUCT_NOT_AVAILABLE_AT_BRANCH,
      );
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  private async getCustomer(userId: string) {
    const customer = await this.prisma.customer.findUnique({
      where: { userId },
      select: { id: true, canOrder: true, coinBalance: true },
    });

    if (!customer) {
      // Auto-create customer profile
      return this.prisma.customer.create({
        data: { userId },
        select: { id: true, canOrder: true, coinBalance: true },
      });
    }

    return customer;
  }

  private async assertCartItemOwnership(
    customerId: string,
    vendorId: string,
    cartItemId: string,
  ) {
    const cart = await this.prisma.cart.findUnique({
      where: { customerId_vendorId: { customerId, vendorId } },
      select: { id: true },
    });

    if (!cart) throw new NotFoundException(CartErrors.NOT_FOUND);

    const cartItem = await this.prisma.cartItem.findFirst({
      where: { id: cartItemId, cartId: cart.id },
    });

    if (!cartItem) throw new NotFoundException(CartErrors.ITEM_NOT_FOUND);
    return cartItem;
  }

  private validateOptions(
    product: CartProduct,
    optionIds: string[],
    variantId?: string,
  ) {
    // Collect all valid option IDs for this product/variant
    const variantGroups = variantId
      ? (product.variants.find((v) => v.id === variantId)?.optionGroups ?? [])
      : [];
    const groups = [...(product.optionGroups ?? []), ...variantGroups];

    const validOptionIds = new Set<string>(
      groups.flatMap((g) => g.options.map((o) => o.id)),
    );

    for (const id of optionIds) {
      if (!validOptionIds.has(id)) {
        throw new BadRequestException(CartErrors.INVALID_OPTION);
      }
    }

    this.validateOptionGroups(groups, optionIds);
  }

  /**
   * Per-group cardinality gate: required groups must have at least
   * max(1 when required, minSelect) picks, no group may exceed maxSelect.
   * Runs on raw option IDs so add/update/checkout share one rule.
   */
  private validateOptionGroups(
    groups: Array<{
      id: string;
      isRequired: boolean;
      minSelect: number;
      maxSelect: number;
      options: Array<{ id: string }>;
    }>,
    optionIds: string[],
  ) {
    const picked = new Set(optionIds);
    // Duplicate IDs in one request count once (checkbox semantics).
    const picksByGroup = new Map<string, number>();
    const groupByOptionId = new Map<string, string>();
    for (const g of groups) {
      picksByGroup.set(g.id, 0);
      for (const o of g.options) groupByOptionId.set(o.id, g.id);
    }
    for (const id of picked) {
      const groupId = groupByOptionId.get(id);
      if (groupId) picksByGroup.set(groupId, picksByGroup.get(groupId)! + 1);
    }

    for (const g of groups) {
      const count = picksByGroup.get(g.id) ?? 0;
      const minimum = g.isRequired ? Math.max(1, g.minSelect) : g.minSelect;
      if (count < minimum) {
        throw new BadRequestException(CartErrors.REQUIRED_OPTION_MISSING);
      }
      if (count > g.maxSelect) {
        throw new BadRequestException(CartErrors.TOO_MANY_OPTIONS);
      }
    }
  }

  private cartIncludes() {
    return {
      items: {
        orderBy: { createdAt: 'asc' as const },
        include: {
          product: {
            select: {
              id: true,
              name: true,
              nameAr: true,
              imageUrl: true,
              basePrice: true,
              comparePrice: true,
              sellByStrip: true,
              stripsPerPackage: true,
              isActive: true,
              hasVariants: true,
              stock: true,
              tracksStock: true,
              offers: {
                where: { isActive: true },
                select: {
                  id: true,
                  variantId: true,
                  offerPrice: true,
                  originalPrice: true,
                  isActive: true,
                  startDate: true,
                  endDate: true,
                },
              },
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
              isActive: true,
              stock: true,
              tracksStock: true,
            },
          },
          selectedOptions: {
            include: {
              option: {
                select: {
                  id: true,
                  name: true,
                  nameAr: true,
                  priceAdded: true,
                  group: { select: { id: true, name: true } },
                },
              },
            },
          },
        },
      },
      vendor: {
        select: {
          id: true,
          storeName: true,
          storeNameAr: true,
          logo: true,
          coverImage: true,
          status: true,
          commissionRate: true,
          isContracted: true,
        },
      },
    };
  }

  private formatCart(cartRaw: unknown, defaultCommissionRate = 10) {
    const cart = cartRaw as CartInclude;
    let subtotal = 0;
    const now = new Date();

    const items = cart.items.map((item) => {
      const activeOffers = (item.product?.offers || []).filter((o) => {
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

      let basePrice = 0;
      let originalBasePrice = 0;

      if (item.customPrice !== null) {
        basePrice = Number(item.customPrice);
        originalBasePrice = basePrice;
      } else if (item.variant) {
        const vBase = Number(item.variant.basePrice || 0);
        const vCompare = (item.variant as any).comparePrice
          ? Number((item.variant as any).comparePrice)
          : null;
        const vOriginal = vCompare && vCompare > vBase ? vCompare : vBase;

        // Check if an active offer specifically targets this variant
        const variantOffer = activeOffers.find(
          (o) => o.variantId === item.variantId,
        );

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
      } else if (item.product) {
        const pBase = Number(item.product.basePrice ?? 0);
        const pCompare = item.product.comparePrice
          ? Number(item.product.comparePrice)
          : null;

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

      // When the customer selected "strip", the package price (and compare
      // price) is divided by the strips per package so totals reflect the
      // actual per-strip rate.
      const sellByStrip =
        item.selectedUnit === 'strip' &&
        item.product?.sellByStrip === true &&
        Number(item.product?.stripsPerPackage ?? 0) > 0;
      const stripDivider = sellByStrip
        ? Number(item.product?.stripsPerPackage)
        : 1;

      const optionsTotal = item.selectedOptions.reduce(
        (sum, so) => sum + Math.round(Number(so.option.priceAdded)),
        0,
      );

      // OrderItem stores integer prices. For strip sales on regular catalog items,
      // ceil (clamped >= 1) prevents fractional EGP rounding from undercharging.
      // Negotiated chat offers (`customPrice !== null`) already carry the exact
      // per-selected-unit price, so never double-divide them.
      const applyStripDivision = sellByStrip && item.customPrice === null;
      const unitBasePrice = applyStripDivision
        ? Math.max(1, Math.ceil(basePrice / stripDivider))
        : Math.round(basePrice);
      const unitPrice = unitBasePrice + optionsTotal;
      const compareUnitPrice =
        originalBasePrice > basePrice
          ? (sellByStrip
              ? Math.max(1, Math.ceil(originalBasePrice / stripDivider))
              : Math.round(originalBasePrice)) + optionsTotal
          : null;
      const totalPrice = unitPrice * item.quantity;

      subtotal += totalPrice;

      const resolvedVariant = item.variant
        ? {
            ...item.variant,
            price: basePrice,
            comparePrice:
              originalBasePrice > basePrice ? originalBasePrice : null,
          }
        : null;

      // Ensure item.product is never null (e.g. for custom negotiated items from chat)
      const resolvedProduct = item.product
        ? {
            ...item.product,
            comparePrice: compareUnitPrice,
          }
        : {
            id: item.productId ?? item.id,
            name: item.customName ?? 'Custom Item',
            nameAr: item.customName ?? 'طلب مخصص',
            imageUrl: item.customImageUrl,
            basePrice: item.customPrice ?? 0,
            comparePrice: null,
            isActive: true,
            sellByStrip: false,
            stripsPerPackage: null,
            hasVariants: false,
            stock: null,
            tracksStock: false,
            offers: [],
          };

      return {
        id: item.id,
        productId: item.productId,
        variantId: item.variantId,
        product: resolvedProduct,
        variant: resolvedVariant,
        options: item.selectedOptions.map((so) => ({
          ...so.option,
          groupName: so.option.group?.name ?? null,
        })),
        quantity: item.quantity,
        selectedUnit: item.selectedUnit,
        specialRequest: item.specialRequest,
        customName: item.customName,
        customPrice: item.customPrice,
        customImageUrl: item.customImageUrl,
        offerMessageId: this.extractOfferMessageId(item.optionHash),
        offerItemIndex: this.extractOfferItemIndex(item.optionHash),
        unitPrice,
        totalPrice,
      };
    });

    const isContracted = cart.vendor?.isContracted ?? false;
    const commissionRate = Number(
      cart.vendor?.commissionRate ?? defaultCommissionRate,
    );
    const serviceFee = !isContracted
      ? Math.round(subtotal * (commissionRate / 100))
      : 0;

    return {
      id: cart.id,
      vendorId: cart.vendorId,
      vendor: cart.vendor,
      items,
      subtotal: Math.round(subtotal * 100) / 100,
      serviceFee,
      itemCount: items.reduce((sum, i) => sum + i.quantity, 0),
    };
  }

  private extractOfferMessageId(optionHash?: string | null): string | null {
    if (!optionHash || !optionHash.startsWith('offer:')) return null;
    const parts = optionHash.split(':');
    return parts[1]?.trim() || null;
  }

  private extractOfferItemIndex(optionHash?: string | null): number | null {
    if (!optionHash || !optionHash.startsWith('offer:')) return null;
    const parts = optionHash.split(':');
    if (parts.length >= 4 && parts[2] === 'i') {
      const parsed = Number(parts[3]);
      if (Number.isInteger(parsed) && parsed >= 0) return parsed;
    }
    return null;
  }

  private resolveOfferItemMaxQuantity(
    meta: Record<string, any>,
    itemIndex: number | null,
  ): number {
    if (
      itemIndex !== null &&
      Array.isArray(meta?.items) &&
      itemIndex >= 0 &&
      itemIndex < meta.items.length
    ) {
      const entry = meta.items[itemIndex];
      const entryQty = Number(entry?.maxQuantity ?? entry?.quantity ?? 1);
      return Number.isInteger(entryQty) && entryQty >= 1
        ? Math.min(99, entryQty)
        : 1;
    }
    const cfgQty = Number(
      meta?.product?.maxQuantity ?? meta?.product?.quantity,
    );
    return Number.isInteger(cfgQty) && cfgQty >= 1 ? Math.min(99, cfgQty) : 1;
  }

  private buildEmptyCart(vendorId: string) {
    return {
      id: null,
      vendorId,
      vendor: null,
      items: [],
      subtotal: 0,
      serviceFee: 0,
      itemCount: 0,
    };
  }
}
