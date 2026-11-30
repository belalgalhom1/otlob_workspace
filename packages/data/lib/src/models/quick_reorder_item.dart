import 'package:api/api.dart';

import '../shared/response_parser.dart';

/// Selected product option attached to a [QuickReorderItem].
class QuickReorderOption {
  const QuickReorderOption({
    required this.id,
    required this.name,
    this.nameAr,
    required this.priceAdded,
  });

  final String id;
  final String name;
  final String? nameAr;
  final double priceAdded;

  factory QuickReorderOption.fromDto(QuickReorderOptionDto dto) {
    return QuickReorderOption(
      id: dto.id,
      name: dto.name,
      nameAr: dto.nameAr.asStringOrNull,
      priceAdded: dto.priceAdded.toDouble(),
    );
  }

  String localizedName(bool isAr) {
    if (isAr && nameAr != null && nameAr!.trim().isNotEmpty) {
      return nameAr!.trim();
    }
    return name;
  }

  Map<String, dynamic> toCartOptionPayload() => {
    'id': id,
    'name': name,
    if (nameAr != null) 'nameAr': nameAr,
    'priceAdded': priceAdded,
  };
}

/// Domain model for a customer's frequently ordered, currently available item
/// returned by `GET /orders/my/quick-reorder`.
class QuickReorderItem {
  const QuickReorderItem({
    required this.key,
    required this.productId,
    required this.productName,
    this.productNameAr,
    this.variantId,
    this.variantName,
    this.variantNameAr,
    required this.selectedUnit,
    required this.optionIds,
    required this.options,
    this.imageUrl,
    required this.unitPrice,
    this.originalPrice,
    required this.vendorId,
    required this.vendorName,
    this.vendorNameAr,
    this.vendorLogo,
    required this.vendorStatus,
    required this.isVendorOpen,
    required this.orderCount,
    required this.lastOrderedAt,
  });

  final String key;
  final String productId;
  final String productName;
  final String? productNameAr;
  final String? variantId;
  final String? variantName;
  final String? variantNameAr;
  final String selectedUnit;
  final List<String> optionIds;
  final List<QuickReorderOption> options;
  final String? imageUrl;
  final double unitPrice;
  final double? originalPrice;
  final String vendorId;
  final String vendorName;
  final String? vendorNameAr;
  final String? vendorLogo;
  final String vendorStatus;
  final bool isVendorOpen;
  final int orderCount;
  final DateTime? lastOrderedAt;

  static double? _jsonNumOrNull(dynamic jsonObj) {
    final val = jsonObj?.value;
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '');
  }

  factory QuickReorderItem.fromDto(QuickReorderItemDto dto) {
    final unit = dto.selectedUnit == QuickReorderItemDtoSelectedUnitEnum.strip
        ? 'strip'
        : 'package';
    return QuickReorderItem(
      key: dto.key,
      productId: dto.productId,
      productName: dto.productName,
      productNameAr: dto.productNameAr.asStringOrNull,
      variantId: dto.variantId.asStringOrNull,
      variantName: dto.variantName.asStringOrNull,
      variantNameAr: dto.variantNameAr.asStringOrNull,
      selectedUnit: unit,
      optionIds: dto.optionIds.toList(growable: false),
      options: dto.options
          .map(QuickReorderOption.fromDto)
          .toList(growable: false),
      imageUrl: dto.imageUrl.asStringOrNull,
      unitPrice: dto.unitPrice.toDouble(),
      originalPrice: _jsonNumOrNull(dto.originalPrice),
      vendorId: dto.vendorId,
      vendorName: dto.vendorName,
      vendorNameAr: dto.vendorNameAr.asStringOrNull,
      vendorLogo: dto.vendorLogo.asStringOrNull,
      vendorStatus: dto.vendorStatus,
      isVendorOpen: dto.isVendorOpen,
      orderCount: dto.orderCount.toInt(),
      lastOrderedAt: DateTime.tryParse(dto.lastOrderedAt),
    );
  }

  String localizedProductName(bool isAr) {
    if (isAr && productNameAr != null && productNameAr!.trim().isNotEmpty) {
      return productNameAr!.trim();
    }
    return productName;
  }

  String? localizedVariantName(bool isAr) {
    if (isAr && variantNameAr != null && variantNameAr!.trim().isNotEmpty) {
      return variantNameAr!.trim();
    }
    final en = variantName?.trim();
    return (en != null && en.isNotEmpty) ? en : null;
  }

  String localizedVendorName(bool isAr) {
    if (isAr && vendorNameAr != null && vendorNameAr!.trim().isNotEmpty) {
      return vendorNameAr!.trim();
    }
    return vendorName;
  }

  bool get hasDiscount => originalPrice != null && originalPrice! > unitPrice;

  /// Canonical options key matching `CartItem.optionsKey` (`sortedIds.join(',')`).
  String get canonicalOptionsKey {
    if (optionIds.isEmpty) return '';
    final sorted = List<String>.from(optionIds)..sort();
    return sorted.join(',');
  }
}
