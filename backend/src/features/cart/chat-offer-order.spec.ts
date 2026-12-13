import { BadRequestException } from '@nestjs/common';
import { MessageType, Role } from '@prisma/client';
import { OrderErrors } from '../../common/constants/response.constants';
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
});
