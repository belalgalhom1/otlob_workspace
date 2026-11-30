import {
  buildQuickReorderItems,
  QuickReorderOrderItemRecord,
} from './quick-reorder.helper';

function makeRecord(
  overrides: Partial<QuickReorderOrderItemRecord> = {},
): QuickReorderOrderItemRecord {
  return {
    productId: 'p1',
    variantId: null,
    selectedUnit: 'package',
    order: {
      id: 'o1',
      createdAt: new Date('2026-11-20T12:00:00Z'),
    },
    selectedOptions: [],
    product: {
      id: 'p1',
      vendorId: 'v1',
      name: 'Classic Burger',
      nameAr: 'برجر كلاسيك',
      imageUrl: '/media/products/burger.jpg',
      basePrice: 120,
      comparePrice: null,
      sellByStrip: false,
      stripsPerPackage: null,
      hasVariants: false,
      stock: 10,
      tracksStock: true,
      isActive: true,
      deletedAt: null,
      offers: [],
      optionGroups: [],
      vendor: {
        id: 'v1',
        storeName: 'Burger King',
        storeNameAr: 'برجر كينج',
        logo: '/media/vendors/logos/bk.png',
        status: 'OPEN',
        deletedAt: null,
        branches: [{ isOpen: true, is24Hours: true, isScheduleActive: false }],
      },
    },
    variant: null,
    ...overrides,
  };
}

describe('buildQuickReorderItems', () => {
  const now = new Date('2026-11-30T12:00:00Z');

  it('deduplicates repeated orders and ranks open stores first, then by frequency and recency', () => {
    const records: QuickReorderOrderItemRecord[] = [
      // Ordered once from closed vendor
      makeRecord({
        productId: 'p-closed',
        order: { id: 'o-closed', createdAt: new Date('2026-11-29T12:00:00Z') },
        product: {
          ...makeRecord().product!,
          id: 'p-closed',
          vendorId: 'v-closed',
          name: 'Closed Pizza',
          vendor: {
            ...makeRecord().product!.vendor!,
            id: 'v-closed',
            status: 'CLOSED',
          },
        },
      }),
      // Ordered twice from open vendor
      makeRecord({
        order: { id: 'o1', createdAt: new Date('2026-11-21T12:00:00Z') },
      }),
      makeRecord({
        order: { id: 'o2', createdAt: new Date('2026-11-28T12:00:00Z') },
      }),
      // Ordered once more recently from open vendor
      makeRecord({
        productId: 'p2',
        order: { id: 'o3', createdAt: new Date('2026-11-29T18:00:00Z') },
        product: {
          ...makeRecord().product!,
          id: 'p2',
          name: 'Chicken Wrap',
          nameAr: 'راب دجاج',
        },
      }),
    ];

    const items = buildQuickReorderItems(records, { limit: 10, now });
    expect(items.map((i) => i.productId)).toEqual(['p1', 'p2', 'p-closed']);
    expect(items[0].orderCount).toBe(2);
    expect(items[0].lastOrderedAt).toBe('2026-11-28T12:00:00.000Z');
    expect(items[2].isVendorOpen).toBe(false);
  });

  it('computes live offer prices, option add-ons, and strip division accurately', () => {
    const rec = makeRecord({
      selectedUnit: 'strip',
      selectedOptions: [
        {
          optionId: 'opt1',
          option: {
            id: 'opt1',
            name: 'Extra Bag',
            nameAr: 'كيس إضافي',
            priceAdded: 5,
            isActive: true,
          },
        },
      ],
      product: {
        ...makeRecord().product!,
        basePrice: 120,
        sellByStrip: true,
        stripsPerPackage: 3,
        offers: [
          {
            id: 'offer1',
            variantId: null,
            offerPrice: 90,
            originalPrice: 120,
            isActive: true,
            startDate: new Date('2026-11-01T00:00:00Z'),
            endDate: new Date('2026-12-31T23:59:59Z'),
          },
        ],
        optionGroups: [
          {
            id: 'grp1',
            isRequired: false,
            minSelect: 0,
            maxSelect: 2,
            options: [
              {
                id: 'opt1',
                name: 'Extra Bag',
                nameAr: 'كيس إضافي',
                priceAdded: 5,
                isActive: true,
              },
            ],
          },
        ],
      },
    });

    const items = buildQuickReorderItems([rec], { now });
    expect(items).toHaveLength(1);
    // 90 / 3 = 30 + 5 option = 35; original = 120 / 3 + 5 = 45
    expect(items[0].unitPrice).toBe(35);
    expect(items[0].originalPrice).toBe(45);
    expect(items[0].selectedUnit).toBe('strip');
    expect(items[0].optionIds).toEqual(['opt1']);
  });

  it('filters out inactive, deleted, out-of-stock, and invalid-option items so 1-tap add never fails', () => {
    const outOfStock = makeRecord({
      productId: 'p-oos',
      product: {
        ...makeRecord().product!,
        id: 'p-oos',
        tracksStock: true,
        stock: 0,
      },
    });

    const missingRequiredOption = makeRecord({
      productId: 'p-req',
      selectedOptions: [],
      product: {
        ...makeRecord().product!,
        id: 'p-req',
        optionGroups: [
          {
            id: 'req-grp',
            isRequired: true,
            minSelect: 1,
            maxSelect: 1,
            options: [
              { id: 'o-sauce', name: 'Garlic', priceAdded: 0, isActive: true },
            ],
          },
        ],
      },
    });

    const inactiveProduct = makeRecord({
      productId: 'p-inactive',
      product: {
        ...makeRecord().product!,
        id: 'p-inactive',
        isActive: false,
      },
    });

    const items = buildQuickReorderItems(
      [outOfStock, missingRequiredOption, inactiveProduct],
      { now },
    );
    expect(items).toEqual([]);
  });
});
