import { BadRequestException } from '@nestjs/common';
import { MessageType, Role } from '@prisma/client';
import { CartErrors, OrderErrors } from '../../common/constants/response.constants';
import { redeemChatOfferMessagesInTx } from '../orders/orders.repository';
import { CartService } from './cart.service';

describe('Chat offer to cart flow (unlisted custom total + catalog offers)', () => {
  const buildCartService = (messageRow: any, productRow?: any) => {
    const createdCartItems: any[] = [];
    const prisma: any = {
      customer: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'cust-1',
          canOrder: true,
          coinBalance: 0,
        }),
      },
      message: {
        findUnique: jest.fn().mockResolvedValue(messageRow),
      },
      product: {
        findFirst: jest.fn().mockResolvedValue(productRow ?? null),
      },
      cart: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'cart-1',
          customerId: 'cust-1',
          vendorId: 'v-1',
          vendor: { isContracted: true, commissionRate: 10 },
          items: createdCartItems,
        }),
      },
      $transaction: jest.fn().mockImplementation(async (cb: any) => {
        const tx = {
          cart: {
            upsert: jest.fn().mockResolvedValue({
              id: 'cart-1',
              customerId: 'cust-1',
              vendorId: 'v-1',
            }),
          },
          cartItem: {
            findFirst: jest.fn().mockResolvedValue(null),
            create: jest.fn().mockImplementation(async ({ data }: any) => {
              const row = {
                id: `ci-${createdCartItems.length + 1}`,
                ...data,
                product: productRow ?? null,
                variant: null,
                selectedOptions: [],
              };
              createdCartItems.push(row);
              return row;
            }),
          },
        };
        return cb(tx);
      }),
    };

    const service = new CartService(prisma, {
      getSettings: jest.fn().mockResolvedValue({ defaultCommissionRate: 10 }),
    } as any);

    return { service, prisma, createdCartItems };
  };

  it('adds an unlisted product offer (productId=null) titled إجمالي الطلب with total price & optional notes', async () => {
    const { service, createdCartItems } = buildCartService({
      id: 'msg-unlisted-1',
      type: MessageType.PRODUCT,
      deletedAt: null,
      createdAt: new Date(),
      sender: { id: 'u-vendor', role: Role.VENDOR_MEMBER },
      conversation: {
        vendorId: 'v-1',
        participants: [{ userId: 'u-cust' }],
      },
      metadata: {
        type: 'OFFER',
        isCustomTotal: true,
        vendorId: 'v-1',
        product: {
          name: 'إجمالي الطلب',
          nameAr: 'إجمالي الطلب',
          isCustomTotal: true,
          price: 185,
          description: '2 علبة فيتامين + شريط مسكن',
          descriptionAr: '2 علبة فيتامين + شريط مسكن',
          image: 'https://cdn.otlob.test/rx.jpg',
          maxQuantity: 1,
        },
      },
    });

    const cart = await service.addItem('u-cust', 'v-1', {
      offerMessageId: 'msg-unlisted-1',
      quantity: 1,
    } as any);

    expect(createdCartItems).toHaveLength(1);
    expect(createdCartItems[0]).toMatchObject({
      productId: null,
      customName: 'إجمالي الطلب',
      customPrice: 185,
      customImageUrl: 'https://cdn.otlob.test/rx.jpg',
      specialRequest: '2 علبة فيتامين + شريط مسكن',
      optionHash: 'offer:msg-unlisted-1',
    });
    expect(cart.subtotal).toBe(185);
    expect(cart.items[0].product.name).toBe('إجمالي الطلب');
    expect(cart.items[0].product.nameAr).toBe('إجمالي الطلب');
    expect(cart.items[0].offerMessageId).toBe('msg-unlisted-1');
  });

  it('accepts catalog offer messages whether metadata uses product.id or product.productId', async () => {
    const catalogProduct = {
      id: 'prod-42',
      vendorId: 'v-1',
      name: 'Burger Meal',
      nameAr: 'وجبة برجر',
      basePrice: 120,
      isActive: true,
      hasVariants: false,
      sellByStrip: false,
      stripsPerPackage: null,
      stock: 10,
      tracksStock: false,
      variants: [],
      optionGroups: [],
      offers: [],
    };
    const { service, createdCartItems } = buildCartService(
      {
        id: 'msg-cat-1',
        type: MessageType.PRODUCT,
        deletedAt: null,
        createdAt: new Date(),
        sender: { id: 'u-vendor', role: Role.VENDOR_MEMBER },
        conversation: {
          vendorId: 'v-1',
          participants: [{ userId: 'u-cust' }],
        },
        metadata: {
          type: 'OFFER',
          vendorId: 'v-1',
          product: {
            id: 'prod-42',
            name: 'Burger Meal',
            price: 99,
            image: 'https://cdn.otlob.test/burger.jpg',
          },
        },
      },
      catalogProduct,
    );

    const cart = await service.addItem('u-cust', 'v-1', {
      productId: 'prod-42',
      offerMessageId: 'msg-cat-1',
      quantity: 1,
    } as any);

    expect(createdCartItems).toHaveLength(1);
    expect(createdCartItems[0].productId).toBe('prod-42');
    expect(createdCartItems[0].customPrice).toBe(99);
    expect(cart.subtotal).toBe(99);
  });

  it('still rejects mismatched productId against catalog offer metadata', async () => {
    const { service } = buildCartService({
      id: 'msg-cat-2',
      type: MessageType.PRODUCT,
      deletedAt: null,
      createdAt: new Date(),
      sender: { id: 'u-vendor', role: Role.VENDOR_MEMBER },
      conversation: {
        vendorId: 'v-1',
        participants: [{ userId: 'u-cust' }],
      },
      metadata: {
        type: 'OFFER',
        vendorId: 'v-1',
        product: {
          id: 'prod-42',
          name: 'Burger Meal',
          price: 99,
        },
      },
    });

    await expect(
      service.addItem('u-cust', 'v-1', {
        productId: 'prod-other',
        offerMessageId: 'msg-cat-2',
        quantity: 1,
      } as any),
    ).rejects.toThrow(new BadRequestException(OrderErrors.INVALID_OFFER_MESSAGE));
  });

  it('adds a multi-product, multi-variant, multi-option + custom item chat offer atomically via addOfferToCart', async () => {
    const createdCartItems: any[] = [];
    const deletedFilters: any[] = [];

    const burgerProduct = {
      id: 'prod-burger',
      vendorId: 'v-1',
      name: 'Signature Burger',
      nameAr: 'برجر سيجنتشر',
      basePrice: 100,
      isActive: true,
      hasVariants: true,
      sellByStrip: false,
      stripsPerPackage: null,
      stock: 20,
      tracksStock: false,
      variants: [
        {
          id: 'var-single',
          name: 'Single',
          basePrice: 100,
          isActive: true,
          stock: 10,
          tracksStock: false,
          optionGroups: [],
        },
        {
          id: 'var-double',
          name: 'Double',
          basePrice: 150,
          isActive: true,
          stock: 10,
          tracksStock: false,
          optionGroups: [],
        },
      ],
      optionGroups: [
        {
          id: 'grp-addons',
          name: 'Add-ons',
          isRequired: false,
          minSelect: 0,
          maxSelect: 3,
          options: [
            {
              id: 'opt-cheese',
              name: 'Extra Cheese',
              nameAr: 'جبنة إضافية',
              priceAdded: 20,
              isActive: true,
              group: { id: 'grp-addons', name: 'Add-ons' },
            },
          ],
        },
      ],
      offers: [],
    };

    const prisma: any = {
      customer: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'cust-1',
          canOrder: true,
          coinBalance: 0,
        }),
      },
      message: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'msg-bundle-1',
          type: MessageType.PRODUCT,
          deletedAt: null,
          createdAt: new Date(),
          sender: { id: 'u-vendor', role: Role.VENDOR_MEMBER },
          conversation: {
            vendorId: 'v-1',
            participants: [{ userId: 'u-cust' }],
          },
          metadata: {
            type: 'OFFER',
            isMultiItem: true,
            vendorId: 'v-1',
            product: {
              name: '3 items offer',
              nameAr: 'عرض 3 أصناف',
              price: 440,
            },
            items: [
              {
                productId: 'prod-burger',
                variantId: 'var-single',
                variantName: 'Single',
                name: 'Signature Burger',
                price: 100,
                quantity: 1,
                optionIds: ['opt-cheese'],
              },
              {
                productId: 'prod-burger',
                variantId: 'var-double',
                variantName: 'Double',
                name: 'Signature Burger',
                price: 140,
                quantity: 2,
                optionIds: [],
              },
              {
                productId: null,
                name: 'Special Sauce Jar',
                price: 40,
                quantity: 1,
                isCustomTotal: true,
              },
            ],
          },
        }),
      },
      product: {
        findFirst: jest.fn().mockResolvedValue(burgerProduct),
      },
      cart: {
        findUnique: jest.fn().mockImplementation(async () => ({
          id: 'cart-1',
          customerId: 'cust-1',
          vendorId: 'v-1',
          vendor: { isContracted: true, commissionRate: 10 },
          items: createdCartItems,
        })),
      },
      $transaction: jest.fn().mockImplementation(async (cb: any) => {
        const tx = {
          cart: {
            upsert: jest.fn().mockResolvedValue({
              id: 'cart-1',
              customerId: 'cust-1',
              vendorId: 'v-1',
            }),
          },
          cartItem: {
            deleteMany: jest.fn().mockImplementation(async (args: any) => {
              deletedFilters.push(args);
              createdCartItems.length = 0;
              return { count: 0 };
            }),
            create: jest.fn().mockImplementation(async ({ data }: any) => {
              const variant = data.variantId
                ? burgerProduct.variants.find((v) => v.id === data.variantId) ??
                  null
                : null;
              const selectedOptions = (data.selectedOptions?.create ?? []).map(
                ({ optionId }: any) => ({
                  option: burgerProduct.optionGroups[0].options.find(
                    (o) => o.id === optionId,
                  ),
                }),
              );
              const row = {
                id: `ci-${createdCartItems.length + 1}`,
                ...data,
                product: data.productId ? burgerProduct : null,
                variant,
                selectedOptions,
              };
              createdCartItems.push(row);
              return row;
            }),
          },
        };
        return cb(tx);
      }),
    };

    const service = new CartService(prisma, {
      getSettings: jest.fn().mockResolvedValue({ defaultCommissionRate: 10 }),
    } as any);

    const cart = await service.addOfferToCart('u-cust', 'v-1', {
      offerMessageId: 'msg-bundle-1',
    });

    expect(deletedFilters).toHaveLength(1);
    expect(createdCartItems).toHaveLength(3);
    expect(createdCartItems.map((i) => i.optionHash)).toEqual([
      'offer:msg-bundle-1:i:0',
      'offer:msg-bundle-1:i:1',
      'offer:msg-bundle-1:i:2',
    ]);
    // Line 1: (100 + 20) * 1 = 120
    // Line 2: 140 * 2 = 280
    // Line 3: 40 * 1 = 40
    // Total = 440
    expect(cart.subtotal).toBe(440);
    expect(cart.itemCount).toBe(4);
    expect(cart.items.every((i) => i.offerMessageId === 'msg-bundle-1')).toBe(
      true,
    );
  });

  it('redeemChatOfferMessagesInTx sums multi-item offer quantities and rejects excess quantities', async () => {
    const updatedMessages: any[] = [];
    const tx: any = {
      $executeRaw: jest.fn().mockResolvedValue(1),
      message: {
        findUnique: jest.fn().mockResolvedValue({
          deletedAt: null,
          metadata: {
            type: 'OFFER',
            isMultiItem: true,
            items: [
              { name: 'Item A', price: 100, quantity: 2 },
              { name: 'Item B', price: 50, quantity: 3 },
            ],
          },
        }),
        update: jest.fn().mockImplementation(async (args: any) => {
          updatedMessages.push(args);
          return args;
        }),
      },
    };

    // Total allowed = 2 + 3 = 5
    await redeemChatOfferMessagesInTx(
      tx,
      [
        { offerMessageId: 'msg-multi-1', quantity: 2 },
        { offerMessageId: 'msg-multi-1', quantity: 3 },
      ],
      'ord-99',
    );
    expect(updatedMessages).toHaveLength(1);
    expect(updatedMessages[0].data.metadata.redeemedOrderId).toBe('ord-99');

    // Exceeding sum (6 > 5) must throw OFFER_QUANTITY_EXCEEDED
    await expect(
      redeemChatOfferMessagesInTx(
        tx,
        [
          { offerMessageId: 'msg-multi-1', quantity: 3 },
          { offerMessageId: 'msg-multi-1', quantity: 3 },
        ],
        'ord-100',
      ),
    ).rejects.toThrow(
      new BadRequestException(CartErrors.OFFER_QUANTITY_EXCEEDED),
    );
  });
});
