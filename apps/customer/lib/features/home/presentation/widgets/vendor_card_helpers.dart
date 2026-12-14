import '../../../../core/providers/platform_settings_provider.dart';

/// Resolves the vendor's square brand logo URL strictly from `logo` / `logoUrl`.
/// Never falls back to the wide `coverImage` banner; returns `''` when no logo
/// is uploaded so the card displays its clean storefront placeholder icon.
String resolveVendorLogoUrl(Map<String, dynamic> vendor) {
  final candidates = [
    vendor['logo'],
    vendor['logoUrl'],
  ];
  for (final raw in candidates) {
    final trimmed = raw?.toString().trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
  }
  return '';
}

/// Resolves the customer-facing delivery price (in EGP) for a vendor card.
///
/// 1. Prefers the exact backend-computed numeric `deliveryFeeAmount` returned
///    by `VendorsService.mapVendorForApp` (which includes zone overrides and
///    platform pricing rules).
/// 2. Falls back to the live backend `PlatformSettingsData` + `distanceKm`
///    using the same formula as `DeliveryFeeCalculator` when a backend response
///    does not yet carry `deliveryFeeAmount`.
/// 3. Falls back to parsing a numeric fee from `deliveryFeeEn` / `deliveryFee`
///    if platform settings have not loaded yet.
double? resolveVendorDeliveryFeeAmount(
  Map<String, dynamic> vendor, {
  PlatformSettingsData? settings,
}) {
  final rawAmount = vendor['deliveryFeeAmount'];
  if (rawAmount is num && rawAmount.isFinite && rawAmount >= 0) {
    return rawAmount.toDouble();
  }
  final parsedAmount = double.tryParse(rawAmount?.toString() ?? '');
  if (parsedAmount != null && parsedAmount.isFinite && parsedAmount >= 0) {
    return parsedAmount;
  }

  if (settings != null) {
    final distanceRaw = vendor['distanceKm'];
    final distanceKm = distanceRaw is num
        ? distanceRaw.toDouble()
        : (double.tryParse(distanceRaw?.toString() ?? '') ?? 0.0);
    final safeDistance = distanceKm.isFinite && distanceKm > 0 ? distanceKm : 0.0;

    double fee = settings.minOrderKm > 0 && safeDistance < settings.minOrderKm
        ? settings.minDistanceFixedPrice
        : settings.baseDeliveryFee + safeDistance * settings.pricePerKm;

    if (settings.maxDeliveryFee > 0 && fee > settings.maxDeliveryFee) {
      fee = settings.maxDeliveryFee;
    }
    if (settings.minDeliveryFee > 0 && fee < settings.minDeliveryFee) {
      fee = settings.minDeliveryFee;
    }

    final baseWhole = fee < 0 ? 0.0 : fee.roundToDouble();
    final goldSurcharge =
        settings.goldTierBonusPerOrder > 0 ? settings.goldTierBonusPerOrder : 0.0;
    return (baseWhole + goldSurcharge).roundToDouble();
  }

  final rawLabel =
      (vendor['deliveryFeeEn'] ?? vendor['deliveryFee'])?.toString().trim() ??
          '';
  if (rawLabel.isEmpty) return null;
  final lower = rawLabel.toLowerCase();
  if (lower.contains('free') || rawLabel.contains('مجاني')) {
    return 0.0;
  }
  final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(rawLabel);
  if (match != null) {
    return double.tryParse(match.group(1) ?? '');
  }
  return null;
}

/// Formats a store distance (in kilometers) with meter precision:
///
/// - Under 1 km: displays meters (`100 م` / `100 m`, `200 م` / `200 m`).
/// - 1 km and above: displays km with up to 2 decimals so 10m–90m differences
///   remain visible (`7.96 كم`, `8.04 كم`) while keeping exact 100m increments
///   clean (`8.1 كم`, `8.2 كم`, `8.0 كم`).
String? formatVendorDistance(num? distanceKm, {required bool isAr}) {
  if (distanceKm == null) return null;
  final d = distanceKm.toDouble();
  if (!d.isFinite || d < 0) return null;

  if (d < 1.0) {
    final meters = (d * 1000).round();
    if (meters >= 1000) {
      return isAr ? '1.0 كم' : '1.0 km';
    }
    return isAr ? '$meters م' : '$meters m';
  }

  final fixed2 = d.toStringAsFixed(2);
  final formatted = fixed2.endsWith('0')
      ? fixed2.substring(0, fixed2.length - 1)
      : fixed2;
  return isAr ? '$formatted كم' : '$formatted km';
}

/// Formats a delivery fee amount into a concise localized label.
///
/// - When [compact] is `false` (wide rows / store header):
///   `'التوصيل 15 ج.م'` / `'Delivery 15 EGP'` (or `'توصيل مجاني'` / `'Free delivery'`).
/// - When [compact] is `true` (3-column home grid cards):
///   `'15 ج.م'` / `'15 EGP'` (or `'مجاني'` / `'Free'`).
String? formatVendorDeliveryPrice(
  double? amount, {
  required bool isAr,
  bool compact = false,
}) {
  if (amount == null || !amount.isFinite || amount < 0) return null;
  if (amount <= 0) {
    if (compact) return isAr ? 'مجاني' : 'Free';
    return isAr ? 'توصيل مجاني' : 'Free delivery';
  }
  final rounded = amount.roundToDouble();
  final formatted = (amount - rounded).abs() < 0.005
      ? rounded.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  if (compact) {
    return isAr ? '$formatted ج.م' : '$formatted EGP';
  }
  return isAr ? 'التوصيل $formatted ج.م' : 'Delivery $formatted EGP';
}

/// Normalizes Arabic/English vendor text to detect duplicate descriptions
/// that simply repeat the store's own name (e.g. `💊 صيدلية الألفي`).
String _normalizeComparisonText(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '') // Arabic diacritics
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

/// Returns `true` when [description] repeats [name] without adding useful detail.
bool isRedundantVendorDescription(String name, String description) {
  final normName = _normalizeComparisonText(name);
  final normDesc = _normalizeComparisonText(description);
  if (normDesc.isEmpty) return true;
  if (normName.isEmpty) return false;
  return normDesc == normName;
}
