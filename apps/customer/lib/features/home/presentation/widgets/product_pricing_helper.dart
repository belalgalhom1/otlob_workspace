/// Helpers for consistent lowest-price ordering and starting-price selection
/// across store product cards and [ProductBottomSheet].
library;

double parseOptionPriceAdded(Map<dynamic, dynamic> option) {
  return double.tryParse(option['priceAdded']?.toString() ?? '0') ?? 0.0;
}

double parseVariantEffectivePrice(Map<dynamic, dynamic> variant) {
  final raw = variant['price'] ?? variant['basePrice'];
  return double.tryParse(raw?.toString() ?? '0') ?? 0.0;
}

double? parseVariantComparePrice(Map<dynamic, dynamic> variant) {
  final raw = variant['comparePrice'];
  if (raw == null) return null;
  return double.tryParse(raw.toString());
}

bool isVariantInStock(Map<dynamic, dynamic> variant) {
  final tracksStock =
      variant['tracksStock'] == null ? true : (variant['tracksStock'] == true);
  final rawStock = variant['stock'];
  final int? stock = rawStock == null
      ? null
      : (rawStock is int ? rawStock : int.tryParse(rawStock.toString()));
  return !(tracksStock && stock != null && stock <= 0);
}

int parseGroupEffectiveMin(Map<dynamic, dynamic> group) {
  final isRequired = group['isRequired'] == true;
  final rawMin = group['minSelect'];
  final minSelect = rawMin is int
      ? rawMin
      : int.tryParse(rawMin?.toString() ?? '0') ?? 0;
  return isRequired ? (minSelect > 0 ? minSelect : 1) : minSelect;
}

/// Returns a new list of option maps sorted ascending by `priceAdded`,
/// preserving original relative order on price ties.
List<Map<String, dynamic>> sortOptionsByPrice(List<dynamic> rawOptions) {
  final indexed = <({int index, double price, Map<String, dynamic> map})>[];
  for (var i = 0; i < rawOptions.length; i++) {
    final entry = rawOptions[i];
    if (entry is! Map) continue;
    final map = Map<String, dynamic>.from(entry);
    indexed.add((index: i, price: parseOptionPriceAdded(map), map: map));
  }
  indexed.sort((a, b) {
    final cmp = a.price.compareTo(b.price);
    return cmp != 0 ? cmp : a.index.compareTo(b.index);
  });
  return [for (final e in indexed) e.map];
}

/// Minimum mandatory surcharge added by all required option groups.
double minRequiredOptionsCost(List<dynamic> rawGroups) {
  double total = 0.0;
  for (final rawGroup in rawGroups) {
    if (rawGroup is! Map) continue;
    final effectiveMin = parseGroupEffectiveMin(rawGroup);
    if (effectiveMin <= 0) continue;
    final sortedOpts = sortOptionsByPrice(
      rawGroup['options'] as List<dynamic>? ?? const [],
    );
    final takeCount =
        effectiveMin < sortedOpts.length ? effectiveMin : sortedOpts.length;
    for (var i = 0; i < takeCount; i++) {
      total += parseOptionPriceAdded(sortedOpts[i]);
    }
  }
  return total;
}

/// Total minimum starting price for [variant], including mandatory options.
double variantStartingPrice(
  Map<dynamic, dynamic> variant,
  List<dynamic> productOptionGroups,
) {
  final variantGroups = variant['optionGroups'] as List<dynamic>? ?? const [];
  return parseVariantEffectivePrice(variant) +
      minRequiredOptionsCost([...productOptionGroups, ...variantGroups]);
}

/// Returns a new list of variant maps sorted ascending by lowest starting
/// price (effective variant price + minimum mandatory option surcharge),
/// preserving original relative order on ties.
List<Map<String, dynamic>> sortVariantsByPrice(
  List<dynamic> rawVariants,
  List<dynamic> productOptionGroups,
) {
  final indexed = <({
    int index,
    double startPrice,
    double basePrice,
    Map<String, dynamic> map,
  })>[];
  for (var i = 0; i < rawVariants.length; i++) {
    final entry = rawVariants[i];
    if (entry is! Map) continue;
    final map = Map<String, dynamic>.from(entry);
    indexed.add((
      index: i,
      startPrice: variantStartingPrice(map, productOptionGroups),
      basePrice: parseVariantEffectivePrice(map),
      map: map,
    ));
  }
  indexed.sort((a, b) {
    final startCmp = a.startPrice.compareTo(b.startPrice);
    if (startCmp != 0) return startCmp;
    final baseCmp = a.basePrice.compareTo(b.basePrice);
    if (baseCmp != 0) return baseCmp;
    return a.index.compareTo(b.index);
  });
  return [for (final e in indexed) e.map];
}

/// Picks the default variant to select when opening a product:
/// 1. Explicit [initialVariantId] if provided and present.
/// 2. Cheapest in-stock variant.
/// 3. Cheapest variant overall if all variants are out of stock.
Map<String, dynamic>? pickDefaultVariant(
  List<dynamic> rawVariants,
  List<dynamic> productOptionGroups, {
  String? initialVariantId,
}) {
  final sorted = sortVariantsByPrice(rawVariants, productOptionGroups);
  if (sorted.isEmpty) return null;

  if (initialVariantId != null && initialVariantId.isNotEmpty) {
    for (final v in sorted) {
      if (v['id']?.toString() == initialVariantId) {
        return v;
      }
    }
  }

  for (final v in sorted) {
    if (isVariantInStock(v)) {
      return v;
    }
  }

  return sorted.first;
}

/// Returns true when the product price varies by variants or priced required
/// option choices and should display the "تبدأ من" / "Starts from" prefix.
bool shouldShowStartsFromPrefix(Map<String, dynamic> item) {
  final variants = item['variants'] as List<dynamic>? ?? const [];
  final hasVariants =
      (item['hasVariants'] == true || variants.isNotEmpty) &&
          variants.isNotEmpty;
  if (hasVariants) return true;

  final optionGroups = item['optionGroups'] as List<dynamic>? ?? const [];
  for (final rawGroup in optionGroups) {
    if (rawGroup is! Map) continue;
    final effectiveMin = parseGroupEffectiveMin(rawGroup);
    if (effectiveMin <= 0) continue;
    final opts = sortOptionsByPrice(
      rawGroup['options'] as List<dynamic>? ?? const [],
    );
    if (opts.length > 1) {
      final minPrice = parseOptionPriceAdded(opts.first);
      final maxPrice = parseOptionPriceAdded(opts.last);
      if (maxPrice > minPrice) return true;
    }
  }
  return false;
}

/// Computes the lowest selectable display price (and optional compare price)
/// for a product card so it matches the default price opened in the bottom sheet.
({double price, double? comparePrice}) computeProductCardPrice(
  Map<String, dynamic> item,
) {
  final variants = item['variants'] as List<dynamic>? ?? const [];
  final productGroups = item['optionGroups'] as List<dynamic>? ?? const [];
  final hasVariants =
      (item['hasVariants'] == true || variants.isNotEmpty) &&
          variants.isNotEmpty;

  if (hasVariants) {
    final defaultVariant = pickDefaultVariant(variants, productGroups);
    if (defaultVariant != null) {
      final variantGroups =
          defaultVariant['optionGroups'] as List<dynamic>? ?? const [];
      final reqCost = minRequiredOptionsCost([
        ...productGroups,
        ...variantGroups,
      ]);
      final vPrice = parseVariantEffectivePrice(defaultVariant);
      final vCompare = parseVariantComparePrice(defaultVariant);
      return (
        price: vPrice + reqCost,
        comparePrice: (vCompare != null && vCompare > vPrice)
            ? vCompare + reqCost
            : null,
      );
    }
  }

  final basePrice =
      double.tryParse((item['price'] ?? item['basePrice'])?.toString() ?? '0') ??
          0.0;
  final rawCompare = double.tryParse(item['comparePrice']?.toString() ?? '');
  final reqCost = minRequiredOptionsCost(productGroups);
  return (
    price: basePrice + reqCost,
    comparePrice: (rawCompare != null && rawCompare > basePrice)
        ? rawCompare + reqCost
        : null,
  );
}
