import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_colors.dart';

enum ExportFormat { excel, pdf }

/// One table section inside a multi-section export (e.g. one analytics tab).
class ExportSection {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;

  /// Optional explicit totals row for PDF rendering. When null and
  /// [includeTotalsRow] is true, [DataExportService.buildSectionTotalRow]
  /// automatically calculates totals for every summable column in the section.
  final List<String>? summaryRow;

  /// Whether to append a highlighted totals row at the bottom of this section's
  /// PDF table (defaults to true).
  final bool includeTotalsRow;

  const ExportSection({
    required this.title,
    required this.headers,
    required this.rows,
    this.summaryRow,
    this.includeTotalsRow = true,
  });
}

class DriverSettlementOrderExportData {
  final String orderNumber;
  final DateTime settledAt;
  final double subtotal;
  final double reimbursedAmount;
  final double collectedCash;
  final double deliveryFee;
  final double netAmount;

  const DriverSettlementOrderExportData({
    required this.orderNumber,
    required this.settledAt,
    required this.subtotal,
    required this.reimbursedAmount,
    required this.collectedCash,
    required this.deliveryFee,
    required this.netAmount,
  });
}

class VendorSettlementOrderExportData {
  final String orderNumber;
  final DateTime settledAt;
  final double subtotal;
  final double commissionAmount;
  final double netVendorEarnings;

  const VendorSettlementOrderExportData({
    required this.orderNumber,
    required this.settledAt,
    required this.subtotal,
    required this.commissionAmount,
    required this.netVendorEarnings,
  });
}

class DriverShiftOrderExportData {
  final String orderNumber;
  final DateTime? pickedUpAt;
  final DateTime? actualDeliveryTime;
  final double deliveryFee;
  final double driverManagerCommission;
  final double platformProfit;
  final double driverEarnings;

  const DriverShiftOrderExportData({
    required this.orderNumber,
    this.pickedUpAt,
    this.actualDeliveryTime,
    required this.deliveryFee,
    required this.driverManagerCommission,
    required this.platformProfit,
    required this.driverEarnings,
  });
}

class DetailedOrderItemExportData {
  final String name;
  final String? variantName;
  final List<String> options;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
  final bool isRejected;
  final String? specialRequest;
  final String? storeName;

  const DetailedOrderItemExportData({
    required this.name,
    this.variantName,
    this.options = const [],
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.isRejected = false,
    this.specialRequest,
    this.storeName,
  });
}

class DetailedOrderVendorPortionExportData {
  final String storeName;
  final String? branchName;
  final String status;
  final double subtotal;
  final double commissionRate;
  final double commissionAmount;
  final double netPayout;
  final bool isContracted;

  const DetailedOrderVendorPortionExportData({
    required this.storeName,
    this.branchName,
    required this.status,
    required this.subtotal,
    required this.commissionRate,
    required this.commissionAmount,
    required this.netPayout,
    required this.isContracted,
  });
}

class DetailedOrderExportData {
  final String orderNumber;
  final String orderTypeLabel;
  final String statusCode;
  final String statusLabel;
  final DateTime? createdAt;
  final DateTime? deliveredAt;
  final String customerName;
  final String? customerPhone;
  final String? deliveryAddress;
  final String? pickupAddress;
  final String? itemDetails;
  final String? vehicleTypeLabel;
  final String storeNames;
  final String? driverNames;
  final String? driverPhone;
  final String paymentMethodLabel;
  final String paymentStatusLabel;
  final double? distanceKm;
  final double subtotal;
  final double deliveryFee;
  final double deliveryFeeBeforeDiscount;
  final double multiVendorDiscountPercent;
  final double multiVendorDiscountAmount;
  final double serviceFee;
  final double tax;
  final double driverBonusFee;
  final double discount;
  final int coinsUsed;
  final double upfrontAmount;
  final double grandTotal;
  final double platformCommission;
  final double netVendorPayout;
  final double driverEarnings;
  final double driverManagerCommission;
  final double platformDeliveryProfit;
  final String? specialRequest;
  final String? cancelReason;
  final List<DetailedOrderVendorPortionExportData> vendorPortions;
  final List<DetailedOrderItemExportData> items;

  const DetailedOrderExportData({
    required this.orderNumber,
    required this.orderTypeLabel,
    required this.statusCode,
    required this.statusLabel,
    this.createdAt,
    this.deliveredAt,
    required this.customerName,
    this.customerPhone,
    this.deliveryAddress,
    this.pickupAddress,
    this.itemDetails,
    this.vehicleTypeLabel,
    required this.storeNames,
    this.driverNames,
    this.driverPhone,
    required this.paymentMethodLabel,
    required this.paymentStatusLabel,
    this.distanceKm,
    required this.subtotal,
    required this.deliveryFee,
    this.deliveryFeeBeforeDiscount = 0,
    this.multiVendorDiscountPercent = 0,
    this.multiVendorDiscountAmount = 0,
    this.serviceFee = 0,
    this.tax = 0,
    this.driverBonusFee = 0,
    this.discount = 0,
    this.coinsUsed = 0,
    this.upfrontAmount = 0,
    required this.grandTotal,
    this.platformCommission = 0,
    this.netVendorPayout = 0,
    this.driverEarnings = 0,
    this.driverManagerCommission = 0,
    this.platformDeliveryProfit = 0,
    this.specialRequest,
    this.cancelReason,
    this.vendorPortions = const [],
    this.items = const [],
  });
}

class DataExportService {
  static String buildCsvContent(
    List<String> headers,
    List<List<String>> rows,
  ) {
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln(headers.map(_csvEscape).join(','));

    for (final row in rows) {
      final cells = List<String>.from(row);
      while (cells.length < headers.length) {
        cells.add('');
      }
      buffer.writeln(
        cells.take(headers.length).map(_csvEscape).join(','),
      );
    }

    return buffer.toString();
  }

  static Future<void> showExportOptions(
    BuildContext context, {
    required String title,
    String? subtitle,
    String? entityName,
    List<ExportSection>? sections,
    required List<String> headers,
    required List<List<String>> rows,
    String? filename,
  }) async {
    final format = await showModalBottomSheet<ExportFormat>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => _ExportFormatSheet(
        title: title,
        subtitle: subtitle,
      ),
    );
    if (format == null || !context.mounted) return;

    final safeName =
        (filename ?? title).replaceAll(RegExp(r'[^\w]+'), '_');
    final isRtl = Localizations.localeOf(context).languageCode == 'ar';

    try {
      switch (format) {
        case ExportFormat.excel:
          if (sections != null && sections.isNotEmpty) {
            await exportSectionsCsv(
              context: context,
              title: title,
              sections: sections,
              filename: safeName,
            );
          } else {
            await exportCsv(
              context: context,
              title: title,
              headers: headers,
              rows: rows,
              filename: safeName,
            );
          }
        case ExportFormat.pdf:
          if (sections != null && sections.isNotEmpty) {
            await exportSectionsPdf(
              context: context,
              title: title,
              subtitle: subtitle,
              entityName: entityName,
              sections: sections,
              filename: safeName,
              isRtl: isRtl,
            );
          } else {
            await exportPdf(
              context: context,
              title: title,
              subtitle: subtitle,
              entityName: entityName,
              headers: headers,
              rows: rows,
              filename: safeName,
              isRtl: isRtl,
            );
          }
      }
    } catch (e) {
      debugPrint('DataExportService export failed: $e');
      if (context.mounted) {
        final isAr =
            Localizations.maybeLocaleOf(context)?.languageCode == 'ar' || isRtl;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'تعذر تصدير التقرير. يرجى المحاولة مرة أخرى.'
                  : 'Failed to export the report. Please try again.',
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Resolves an iPad-safe popover anchor rect before any async gap.
  static Rect? _resolveShareOrigin(BuildContext context) {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      final origin = renderObject.localToGlobal(Offset.zero);
      final size = renderObject.size;
      if (size.width > 0 && size.height > 0) {
        return origin & size;
      }
    }
    final screenSize = MediaQuery.maybeSizeOf(context);
    if (screenSize != null && screenSize.width > 0 && screenSize.height > 0) {
      return Rect.fromCenter(
        center: Offset(screenSize.width / 2, screenSize.height / 2),
        width: 1,
        height: 1,
      );
    }
    return null;
  }

  static String _csvEscape(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  static Future<void> exportCsv({
    required BuildContext context,
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    required String filename,
  }) async {
    final shareOrigin = _resolveShareOrigin(context);
    final content = buildCsvContent(headers, rows);

    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${filename}_$stamp.csv');
    await file.writeAsString(content);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        title: title,
        subject: title,
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  static final RegExp _arabicCharsRegex = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  /// Returns true when [text] contains any Arabic script characters.
  static bool containsArabic(String text) => _arabicCharsRegex.hasMatch(text);

  /// Resolves per-string [pw.TextDirection] so Arabic text is always shaped
  /// (even inside English reports), while pure Latin/numeric/date/phone tokens
  /// stay strictly LTR (so signs, dates, and phone prefixes never flip in RTL).
  static pw.TextDirection resolveTextDirection(
    String text, {
    required bool isRtl,
  }) {
    if (containsArabic(text)) {
      return pw.TextDirection.rtl;
    }
    return pw.TextDirection.ltr;
  }

  /// Orders logical columns for `pw.Table`, which always renders left-to-right:
  /// - Arabic (`isRtl == true`): reverses columns so logical column 0 sits on
  ///   the far right and columns read right-to-left.
  /// - English (`isRtl == false`): preserves left-to-right order so logical
  ///   column 0 sits on the far left.
  static List<T> orderTableColumnsForDirection<T>(
    List<T> columns, {
    required bool isRtl,
  }) {
    return isRtl ? columns.reversed.toList() : List<T>.from(columns);
  }

  /// Remaps logical column index keys to match [orderTableColumnsForDirection].
  static Map<int, V> remapColumnMapForDirection<V>(
    Map<int, V> source,
    int columnCount, {
    required bool isRtl,
  }) {
    if (!isRtl) return Map<int, V>.from(source);
    return {
      for (final entry in source.entries)
        (columnCount - 1 - entry.key): entry.value,
    };
  }

  static bool _resolveIsRtl(BuildContext context, bool? isRtl) {
    return isRtl ?? (Localizations.maybeLocaleOf(context)?.languageCode == 'ar');
  }

  static Future<({pw.Font base, pw.Font bold})> _loadPdfFonts({
    pw.Font? baseFont,
    pw.Font? boldFontOverride,
  }) async {
    if (baseFont != null && boldFontOverride != null) {
      return (base: baseFont, bold: boldFontOverride);
    }
    try {
      final regular = await PdfGoogleFonts.cairoRegular();
      final bold = await PdfGoogleFonts.cairoBold();
      return (base: regular, bold: bold);
    } catch (_) {
      return (base: pw.Font.helvetica(), bold: pw.Font.helveticaBold());
    }
  }

  static pw.TextAlign _textAlignForAlignment(pw.Alignment alignment) {
    if (alignment.x < 0) return pw.TextAlign.left;
    if (alignment.x > 0) return pw.TextAlign.right;
    return pw.TextAlign.center;
  }

  static Map<int, pw.Alignment> _defaultCellAlignments(
    List<String> logicalHeaders, {
    required bool isRtl,
  }) {
    final startAlign =
        isRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft;
    final map = <int, pw.Alignment>{};
    for (var i = 0; i < logicalHeaders.length; i++) {
      final h = logicalHeaders[i].toLowerCase();
      final isTextColumn = h.contains('الاسم') ||
          h.contains('name') ||
          h.contains('متجر') ||
          h.contains('store') ||
          h.contains('vendor') ||
          h.contains('سائق') ||
          h.contains('driver') ||
          h.contains('منتج') ||
          h.contains('product') ||
          h.contains('وصف') ||
          h.contains('description') ||
          h.contains('مؤشر') ||
          h.contains('metric') ||
          h.contains('نوع') ||
          h.contains('type') ||
          h.contains('رقم الطلب') ||
          h.contains('order #');
      map[i] = isTextColumn ? startAlign : pw.Alignment.center;
    }
    return map;
  }

  static Uint8List? _cachedLogoBytes;

  static Future<pw.ImageProvider?> _loadBrandLogo({
    Uint8List? logoBytesOverride,
  }) async {
    if (logoBytesOverride != null && logoBytesOverride.isNotEmpty) {
      return pw.MemoryImage(logoBytesOverride);
    }
    if (_cachedLogoBytes != null && _cachedLogoBytes!.isNotEmpty) {
      return pw.MemoryImage(_cachedLogoBytes!);
    }
    const candidates = <String>[
      'packages/ui_kit/assets/otlob_logo.png',
      'assets/otlob_logo.png',
      'assets/logo_without_background.png',
      'assets/logo.png',
    ];
    for (final assetPath in candidates) {
      try {
        final data = await rootBundle.load(assetPath);
        if (data.lengthInBytes > 0) {
          final bytes = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
          _cachedLogoBytes = bytes;
          return pw.MemoryImage(bytes);
        }
      } catch (_) {
        // Asset not registered in this bundle or binding not initialized.
      }
    }
    return null;
  }

  static bool _isRankOrIndexHeader(String header) {
    final h = header.trim().toLowerCase();
    return h == '#' ||
        h == 'م' ||
        h == 'no' ||
        h == 'no.' ||
        h.contains('ترتيب') ||
        h.contains('rank');
  }

  static bool _isKeyValueSummaryTable(List<String> headers) {
    if (headers.length != 2) return false;
    final h0 = headers[0].trim().toLowerCase();
    final h1 = headers[1].trim().toLowerCase();
    final firstIsKey = h0.contains('مؤشر') ||
        h0.contains('بند') ||
        h0.contains('بيان') ||
        h0.contains('metric') ||
        h0.contains('item') ||
        h0.contains('label');
    final secondIsValue = h1.contains('قيمة') ||
        h1.contains('value') ||
        h1.contains('إجمالي') ||
        h1.contains('total');
    return firstIsKey && secondIsValue;
  }

  static bool _isNonSummableHeader(String header) {
    final h = header.trim().toLowerCase();
    if (_isRankOrIndexHeader(h)) return true;
    const blockedKeywords = <String>[
      'هاتف',
      'phone',
      'رقم الطلب',
      'order #',
      'order no',
      'تاريخ',
      'date',
      'يبدأ',
      'ينتهي',
      'start',
      'end',
      'فترة',
      'period',
      'وقت',
      'time',
      'الاستلام',
      'التسليم',
      'pickup',
      'delivered at',
      'الرصيد بعد',
      'balance after',
      'الرصيد المتبقي',
      'تقييم',
      'rating',
      'متوسط',
      'average',
      'avg',
      'نسبة',
      'معدل',
      'rate',
      'قبول',
      'acceptance',
      '%',
      'كود',
      'code',
      'حالة',
      'status',
      'مستوى',
      'tier',
      'اسم',
      'name',
      'متجر',
      'store',
      'vendor',
      'سائق',
      'driver',
      'عميل',
      'customer',
      'منتج',
      'product',
      'نوع',
      'type',
      'وصف',
      'description',
    ];
    // Allow composite headers like "طلبات أفضل منتج" / "Top Product Orders" or
    // "مسؤول السائقين" / "Driver Earnings" where a numeric metric keyword is
    // explicitly present alongside an entity word.
    const explicitMetricKeywords = <String>[
      'طلبات',
      'orders',
      'كمية',
      'quantity',
      'units',
      'إيرادات',
      'revenue',
      'عمولة',
      'commission',
      'أرباح',
      'ربح',
      'earnings',
      'profit',
      'مبلغ',
      'amount',
      'إنفاق',
      'spent',
      'عملات',
      'coins',
      'محفظة',
      'wallet',
      'رسوم',
      'fee',
      'ساعات',
      'hours',
      'مكتملة',
      'completed',
      'ملغية',
      'cancelled',
      'مسؤول',
      'share',
      'cut',
      'صافي',
      'net',
      'قيمة',
      'subtotal',
      'مسترد',
      'reimbursed',
      'محصل',
      'collected',
      'خصم',
      'discount',
      'ضريبة',
      'tax',
      'عدد',
      'count',
    ];
    final hasExplicitMetric =
        explicitMetricKeywords.any((kw) => h.contains(kw));
    if (hasExplicitMetric) {
      // Still never sum rates/averages/running balance-after/order numbers/dates.
      const hardBlocked = <String>[
        'الرصيد بعد',
        'balance after',
        'متوسط',
        'average',
        'avg',
        'نسبة',
        'معدل',
        'rate',
        'قبول',
        'acceptance',
        '%',
        'تقييم',
        'rating',
        'رقم الطلب',
        'order #',
        'تاريخ',
        'date',
      ];
      return hardBlocked.any((kw) => h.contains(kw));
    }
    return blockedKeywords.any((kw) => h.contains(kw));
  }

  static final RegExp _numericCellPattern = RegExp(
    r'^([+-]?\d{1,3}(?:,\d{3})+|[+-]?\d+)(?:\.(\d+))?(?:\s*([^\d\s%:/–-]+(?:\s+[^\d\s%:/–-]+)?))?$',
  );

  static ({
    double value,
    int decimals,
    bool hasGrouping,
    String suffix,
  })? _parseSummableCell(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed == '-' ||
        trimmed == '—' ||
        trimmed.toLowerCase() == 'n/a') {
      return null;
    }
    if (trimmed.contains('%') ||
        trimmed.contains(':') ||
        trimmed.contains('/')) {
      return null;
    }
    final match = _numericCellPattern.firstMatch(trimmed);
    if (match == null) return null;

    final intPart = match.group(1)!;
    final decPart = match.group(2);
    final suffix = (match.group(3) ?? '').trim();

    // Guard against unformatted phone numbers (e.g. 01012345678 or +201012345678)
    // that carry no decimal part and no unit suffix.
    if (decPart == null && suffix.isEmpty) {
      final digitsOnly = intPart.replaceAll(RegExp(r'[^\d]'), '');
      if (digitsOnly.length >= 10 &&
          (intPart.startsWith('0') || intPart.startsWith('+'))) {
        return null;
      }
    }

    final normalizedNumber =
        '${intPart.replaceAll(',', '')}${decPart != null ? '.$decPart' : ''}';
    final parsed = double.tryParse(normalizedNumber);
    if (parsed == null || !parsed.isFinite) return null;

    return (
      value: parsed,
      decimals: decPart?.length ?? 0,
      hasGrouping: intPart.contains(','),
      suffix: suffix,
    );
  }

  static String _formatTotalValue({
    required double total,
    required int decimals,
    required bool hasGrouping,
    required String suffix,
  }) {
    final safeTotal = total.abs() < 1e-9 ? 0.0 : total;
    final String formattedNumber;
    if (hasGrouping) {
      final pattern = decimals > 0 ? '#,##0.${'0' * decimals}' : '#,##0';
      formattedNumber = NumberFormat(pattern, 'en_US').format(safeTotal);
    } else {
      formattedNumber = decimals > 0
          ? safeTotal.toStringAsFixed(decimals)
          : safeTotal.round().toString();
    }
    return suffix.isEmpty ? formattedNumber : '$formattedNumber $suffix';
  }

  /// Automatically computes a per-column totals row for a PDF table section.
  ///
  /// Returns `null` when [rows] is empty, the table is a 2-column key-value
  /// summary table, the last row already represents a total, or no columns
  /// contain summable numeric values.
  static List<String>? buildSectionTotalRow({
    required List<String> headers,
    required List<List<String>> rows,
    required bool isRtl,
  }) {
    if (headers.isEmpty || rows.isEmpty) return null;
    if (_isKeyValueSummaryTable(headers)) return null;

    final lastRow = rows.last;
    if (lastRow.isNotEmpty) {
      final firstCell = lastRow.first.trim().toLowerCase();
      final secondCell =
          lastRow.length > 1 ? lastRow[1].trim().toLowerCase() : '';
      if (firstCell.startsWith('الإجمالي') ||
          firstCell == 'total' ||
          firstCell.startsWith('grand total') ||
          secondCell.startsWith('الإجمالي') ||
          secondCell == 'total') {
        return null;
      }
    }

    final paddedRows = _toPdfRows(rows, headers.length);
    final totalRow = List<String>.filled(headers.length, '-');
    var hasAnySummableColumn = false;

    for (var col = 0; col < headers.length; col++) {
      if (_isNonSummableHeader(headers[col])) continue;

      double sum = 0.0;
      int maxDecimals = 0;
      bool anyGrouping = false;
      String? commonSuffix;
      int parsedCount = 0;
      bool validColumn = true;

      for (final row in paddedRows) {
        final cell = row[col].trim();
        if (cell.isEmpty ||
            cell == '-' ||
            cell == '—' ||
            cell.toLowerCase() == 'n/a') {
          continue;
        }
        final parsed = _parseSummableCell(cell);
        if (parsed == null) {
          validColumn = false;
          break;
        }
        if (commonSuffix == null) {
          commonSuffix = parsed.suffix;
        } else if (commonSuffix != parsed.suffix) {
          validColumn = false;
          break;
        }
        sum += parsed.value;
        if (parsed.decimals > maxDecimals) maxDecimals = parsed.decimals;
        if (parsed.hasGrouping) anyGrouping = true;
        parsedCount++;
      }

      if (validColumn && parsedCount > 0) {
        totalRow[col] = _formatTotalValue(
          total: sum,
          decimals: maxDecimals,
          hasGrouping: anyGrouping,
          suffix: commonSuffix ?? '',
        );
        hasAnySummableColumn = true;
      }
    }

    if (!hasAnySummableColumn) return null;

    final labelCol = (headers.length > 1 && _isRankOrIndexHeader(headers[0]))
        ? 1
        : 0;
    totalRow[labelCol] = isRtl ? 'الإجمالي' : 'Total';
    if (labelCol == 1) {
      totalRow[0] = '-';
    }
    return totalRow;
  }

  static pw.Widget _buildBrandMark({
    required PdfColor brandAccent,
    required bool supportsArabic,
    pw.ImageProvider? logoImage,
  }) {
    final textMark = pw.Directionality(
      textDirection: pw.TextDirection.ltr,
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(
            'OTLOB',
            textDirection: pw.TextDirection.ltr,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: brandAccent,
            ),
          ),
          if (supportsArabic) ...[
            pw.Text(
              '  |  ',
              textDirection: pw.TextDirection.ltr,
              style: const pw.TextStyle(fontSize: 11, color: PdfColors.white),
            ),
            pw.Text(
              'اطلب',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: brandAccent,
              ),
            ),
          ],
        ],
      ),
    );

    if (logoImage == null) return textMark;

    return pw.Directionality(
      textDirection: pw.TextDirection.ltr,
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: brandAccent, width: 0.8),
            ),
            child: pw.Image(
              logoImage,
              height: 26,
              fit: pw.BoxFit.contain,
            ),
          ),
          pw.SizedBox(width: 8),
          textMark,
        ],
      ),
    );
  }

  static pw.Widget _buildLabelValueRow({
    required String label,
    required String value,
    required bool isRtl,
    required pw.TextStyle labelStyle,
    pw.TextStyle? valueStyle,
  }) {
    final labelDir = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(
          '$label:',
          textDirection: labelDir,
          style: labelStyle,
        ),
        pw.SizedBox(width: 4),
        pw.Text(
          value,
          textDirection: resolveTextDirection(value, isRtl: isRtl),
          style: valueStyle ?? labelStyle,
        ),
      ],
    );
  }

  static pw.Widget _buildPageFooter({
    required pw.Context ctx,
    required String caption,
    required bool isRtl,
    required PdfColor borderColor,
  }) {
    final dir = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final style = pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600);
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: borderColor, width: 0.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            caption,
            textDirection: dir,
            style: style,
          ),
          pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Text(
                isRtl ? 'صفحة' : 'Page',
                textDirection: dir,
                style: style,
              ),
              pw.SizedBox(width: 4),
              pw.Text(
                '${ctx.pageNumber} / ${ctx.pagesCount}',
                textDirection: pw.TextDirection.ltr,
                style: style,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Table _buildDirectionalTable({
    required pw.Context context,
    required List<String> headers,
    required List<List<String>> rows,
    required bool isRtl,
    required PdfColor brandPrimary,
    required PdfColor borderColor,
    required PdfColor bgZebra,
    Map<int, pw.TableColumnWidth>? columnWidths,
    Map<int, pw.Alignment>? cellAlignments,
    double headerFontSize = 8.5,
    double cellFontSize = 8.5,
    double headerHeight = 26,
    double cellHeight = 22,
    pw.EdgeInsets cellPadding =
        const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    bool highlightLastRowAsTotal = false,
    PdfColor? totalRowBg,
  }) {
    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final normalizedRows = _toPdfRows(rows, headers.length);

    final logicalAlignments =
        cellAlignments ?? _defaultCellAlignments(headers, isRtl: isRtl);
    final visualHeaders =
        orderTableColumnsForDirection(headers, isRtl: isRtl);
    final visualRows = normalizedRows
        .map((r) => orderTableColumnsForDirection(r, isRtl: isRtl))
        .toList();
    final visualWidths = columnWidths != null
        ? remapColumnMapForDirection(
            columnWidths,
            headers.length,
            isRtl: isRtl,
          )
        : null;
    final visualAlignments = remapColumnMapForDirection(
      logicalAlignments,
      headers.length,
      isRtl: isRtl,
    );

    final headerStyle = pw.TextStyle(
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
      fontSize: headerFontSize,
    );
    final baseCellStyle = pw.TextStyle(
      fontSize: cellFontSize,
      color: PdfColors.grey900,
    );
    final totalCellStyle = pw.TextStyle(
      fontSize: cellFontSize,
      fontWeight: pw.FontWeight.bold,
      color: brandPrimary,
    );

    final headerWidgets = <pw.Widget>[
      for (var i = 0; i < visualHeaders.length; i++)
        pw.Text(
          visualHeaders[i],
          style: headerStyle,
          textAlign: _textAlignForAlignment(
            visualAlignments[i] ?? pw.Alignment.center,
          ),
          textDirection: resolveTextDirection(
            visualHeaders[i],
            isRtl: isRtl,
          ),
        ),
    ];

    final lastRowNum = normalizedRows.length;

    return pw.TableHelper.fromTextArray(
      context: context,
      headers: headerWidgets,
      data: visualRows,
      headerDirection: direction,
      tableDirection: direction,
      border: pw.TableBorder.all(color: borderColor, width: 0.5),
      headerStyle: headerStyle,
      headerDecoration: pw.BoxDecoration(color: brandPrimary),
      headerHeight: headerHeight,
      cellHeight: cellHeight,
      cellPadding: cellPadding,
      cellStyle: baseCellStyle,
      rowDecoration: const pw.BoxDecoration(color: PdfColors.white),
      oddRowDecoration: pw.BoxDecoration(color: bgZebra),
      columnWidths: visualWidths,
      headerAlignments: visualAlignments,
      cellAlignments: visualAlignments,
      cellDecoration: highlightLastRowAsTotal
          ? (index, data, rowNum) {
              if (rowNum == lastRowNum) {
                return pw.BoxDecoration(
                  color: totalRowBg ?? PdfColor.fromInt(0xFFE2E8F0),
                );
              }
              return const pw.BoxDecoration();
            }
          : null,
      cellBuilder: (colIndex, cellData, rowNum) {
        final text = cellData?.toString() ?? '';
        final align = visualAlignments[colIndex] ?? pw.Alignment.center;
        final isTotalRow = highlightLastRowAsTotal && rowNum == lastRowNum;
        return pw.Text(
          text,
          style: isTotalRow ? totalCellStyle : baseCellStyle,
          textAlign: _textAlignForAlignment(align),
          textDirection: resolveTextDirection(text, isRtl: isRtl),
        );
      },
    );
  }

  static Future<void> exportPdf({
    required BuildContext context,
    required String title,
    String? subtitle,
    String? entityName,
    required List<String> headers,
    required List<List<String>> rows,
    required String filename,
    bool? isRtl,
  }) async {
    final resolvedRtl = _resolveIsRtl(context, isRtl);
    // If table has more than 10 columns, split cleanly into 2 readable pages
    if (headers.length > 10) {
      final paddedRows = _toPdfRows(rows, headers.length);
      final fixedCount = headers.length >= 3 ? 3 : 1;
      final fixedHeaders = headers.sublist(0, fixedCount);
      final dynamicHeaders = headers.sublist(fixedCount);
      final half = (dynamicHeaders.length / 2).ceil();

      final s1Headers = [...fixedHeaders, ...dynamicHeaders.sublist(0, half)];
      final s2Headers = [...fixedHeaders, ...dynamicHeaders.sublist(half)];

      final s1Rows = paddedRows
          .map((r) => [
                ...r.sublist(0, fixedCount),
                ...r.sublist(fixedCount, fixedCount + half),
              ])
          .toList();

      final s2Rows = paddedRows
          .map((r) => [
                ...r.sublist(0, fixedCount),
                ...r.sublist(fixedCount + half),
              ])
          .toList();

      await exportSectionsPdf(
        context: context,
        title: title,
        subtitle: subtitle,
        entityName: entityName,
        sections: [
          ExportSection(
            title: resolvedRtl
                ? 'القسم الأول - البيانات الأساسية والمالية'
                : 'Section 1 - Financial Overview',
            headers: s1Headers,
            rows: s1Rows,
          ),
          ExportSection(
            title: resolvedRtl
                ? 'القسم الثاني - مؤشرات الأداء والتشغيل'
                : 'Section 2 - Operational Breakdown',
            headers: s2Headers,
            rows: s2Rows,
          ),
        ],
        filename: filename,
        isRtl: resolvedRtl,
      );
    } else {
      await exportSectionsPdf(
        context: context,
        title: title,
        subtitle: subtitle,
        entityName: entityName,
        sections: [ExportSection(title: title, headers: headers, rows: rows)],
        filename: filename,
        isRtl: resolvedRtl,
      );
    }
  }

  static Map<int, pw.TableColumnWidth> _buildTableColumnWidths(
    List<String> headers,
  ) {
    final widths = <int, pw.TableColumnWidth>{};
    for (var i = 0; i < headers.length; i++) {
      final h = headers[i].toLowerCase();
      if (h == '#' || h.contains('ترتيب') || h.contains('rank')) {
        widths[i] = const pw.FixedColumnWidth(38);
      } else if (h.contains('هاتف') || h.contains('phone')) {
        widths[i] = const pw.FixedColumnWidth(76);
      } else if (h.contains('سائق') || h.contains('driver')) {
        widths[i] = const pw.FlexColumnWidth(2.0);
      } else if (h.contains('متجر') || h.contains('store')) {
        widths[i] = const pw.FlexColumnWidth(1.5);
      } else if (h == 'أفضل منتج' || h == 'top product') {
        widths[i] = const pw.FlexColumnWidth(1.4);
      } else if (h.contains('يبدأ') ||
          h.contains('ينتهي') ||
          h.contains('start') ||
          h.contains('end') ||
          h.contains('تاريخ') ||
          h.contains('date')) {
        widths[i] = const pw.FixedColumnWidth(66);
      } else if (h.contains('فترة') || h.contains('period')) {
        widths[i] = const pw.FixedColumnWidth(50);
      } else if (h.contains('أرباح') ||
          h.contains('رسوم') ||
          h.contains('مسؤول') ||
          h.contains('earnings') ||
          h.contains('fee') ||
          h.contains('cut') ||
          h.contains('profit')) {
        widths[i] = const pw.FlexColumnWidth(1.6);
      } else if (h.contains('عمولة') ||
          h.contains('commission') ||
          h.contains('إيرادات') ||
          h.contains('revenue') ||
          h.contains('محفظة') ||
          h.contains('wallet')) {
        widths[i] = const pw.FlexColumnWidth(1.1);
      } else {
        widths[i] = const pw.FlexColumnWidth(1.0);
      }
    }
    return widths;
  }

  /// Multi-section PDF: every section starts on its own page, so a full
  /// analytics report lands in one file with one page per tab/section.
  static Future<void> exportSectionsPdf({
    required BuildContext context,
    required String title,
    String? subtitle,
    String? entityName,
    required List<ExportSection> sections,
    required String filename,
    bool? isRtl,
  }) async {
    final resolvedRtl = _resolveIsRtl(context, isRtl);
    final shareOrigin = _resolveShareOrigin(context);
    final bytes = await buildSectionsPdfBytes(
      title: title,
      subtitle: subtitle,
      entityName: entityName,
      sections: sections,
      isRtl: resolvedRtl,
    );
    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${filename}_$stamp.pdf',
      bounds: shareOrigin,
    );
  }

  static Future<Uint8List> buildSectionsPdfBytes({
    required String title,
    String? subtitle,
    String? entityName,
    required List<ExportSection> sections,
    bool isRtl = true,
    pw.Font? baseFont,
    pw.Font? boldFontOverride,
    Uint8List? logoBytes,
  }) async {
    // Resolve entity/driver name if not explicitly passed
    String? resolvedEntity = entityName?.trim();
    if ((resolvedEntity == null || resolvedEntity.isEmpty) &&
        title.contains(':')) {
      resolvedEntity = title.split(':').sublist(1).join(':').trim();
    }
    final doc = pw.Document();

    final fonts = await _loadPdfFonts(
      baseFont: baseFont,
      boldFontOverride: boldFontOverride,
    );
    final logoImage = await _loadBrandLogo(logoBytesOverride: logoBytes);
    final font = fonts.base;
    final boldFont = fonts.bold;
    final supportsArabic = font is pw.TtfFont;

    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final startTextAlign = isRtl ? pw.TextAlign.right : pw.TextAlign.left;
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    final brandPrimary = PdfColor.fromInt(0xFF0F172A); // Slate 900
    final brandAccent = PdfColor.fromInt(0xFFE5A93C); // Otlob Gold
    final bgZebra = PdfColor.fromInt(0xFFF8FAFC); // Slate 50
    final borderColor = PdfColor.fromInt(0xFFE2E8F0); // Slate 200
    final cardBg = PdfColor.fromInt(0xFFF1F5F9); // Slate 100
    final totalRowBg = PdfColor.fromInt(0xFFFDF6E7); // Soft Otlob Gold Tint

    // Prevent crushed/broken text: if any section has > 10 columns, split into parts
    final normalizedSections = <ExportSection>[];
    for (final sec in sections) {
      // In A4 landscape, up to 9-10 columns fit with ample room without line breaks.
      if (sec.headers.length > 10) {
        final paddedRows = _toPdfRows(sec.rows, sec.headers.length);
        final fixedCount = sec.headers.length >= 3 ? 3 : 1;
        final fixedHeaders = sec.headers.sublist(0, fixedCount);
        final dynamicHeaders = sec.headers.sublist(fixedCount);
        final half = (dynamicHeaders.length / 2).ceil();

        final s1Headers = [...fixedHeaders, ...dynamicHeaders.sublist(0, half)];
        final s2Headers = [...fixedHeaders, ...dynamicHeaders.sublist(half)];

        final s1Rows = paddedRows
            .map((r) => [
                  ...r.sublist(0, fixedCount),
                  ...r.sublist(fixedCount, fixedCount + half),
                ])
            .toList();

        final s2Rows = paddedRows
            .map((r) => [
                  ...r.sublist(0, fixedCount),
                  ...r.sublist(fixedCount + half),
                ])
            .toList();

        List<String>? s1Summary;
        List<String>? s2Summary;
        if (sec.summaryRow != null) {
          final paddedSummary =
              _toPdfRows([sec.summaryRow!], sec.headers.length).first;
          s1Summary = [
            ...paddedSummary.sublist(0, fixedCount),
            ...paddedSummary.sublist(fixedCount, fixedCount + half),
          ];
          s2Summary = [
            ...paddedSummary.sublist(0, fixedCount),
            ...paddedSummary.sublist(fixedCount + half),
          ];
        }

        normalizedSections.add(ExportSection(
          title: '${sec.title} (${isRtl ? 'الجزء 1' : 'Part 1'})',
          headers: s1Headers,
          rows: s1Rows,
          summaryRow: s1Summary,
          includeTotalsRow: sec.includeTotalsRow,
        ));
        normalizedSections.add(ExportSection(
          title: '${sec.title} (${isRtl ? 'الجزء 2' : 'Part 2'})',
          headers: s2Headers,
          rows: s2Rows,
          summaryRow: s2Summary,
          includeTotalsRow: sec.includeTotalsRow,
        ));
      } else {
        normalizedSections.add(sec);
      }
    }

    for (var s = 0; s < normalizedSections.length; s++) {
      final section = normalizedSections[s];
      final sectionSubtitle =
          normalizedSections.length > 1 ? section.title : subtitle;
      final totalRow = section.summaryRow ??
          (section.includeTotalsRow
              ? buildSectionTotalRow(
                  headers: section.headers,
                  rows: section.rows,
                  isRtl: isRtl,
                )
              : null);
      final tableRows = totalRow != null
          ? <List<String>>[...section.rows, totalRow]
          : section.rows;

      doc.addPage(
        pw.MultiPage(
          pageTheme: pw.PageTheme(
            pageFormat: PdfPageFormat.a4.landscape,
            theme: pw.ThemeData.withFont(base: font, bold: boldFont),
            textDirection: direction,
            margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          ),
          footer: (pw.Context ctx) => _buildPageFooter(
            ctx: ctx,
            caption: isRtl
                ? 'منصة اطلب - تقرير بيانات إحصائية رسمي معتمد'
                : 'Otlob Platform - Official Operations & Analytics Report',
            isRtl: isRtl,
            borderColor: borderColor,
          ),
          build: (pw.Context context) {
            return [
              // 1. Executive Top Banner with Otlob Branding
              // Note: pw.Row and pw.Column automatically mirror on pageTheme.textDirection
              // (CrossAxisAlignment.start = right in RTL, left in LTR).
              pw.Container(
                decoration: pw.BoxDecoration(
                  color: brandPrimary,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            title,
                            textAlign: startTextAlign,
                            textDirection:
                                resolveTextDirection(title, isRtl: isRtl),
                            style: pw.TextStyle(
                              fontSize: 16,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                          if (sectionSubtitle != null &&
                              sectionSubtitle.isNotEmpty) ...[
                            pw.SizedBox(height: 2),
                            pw.Text(
                              sectionSubtitle,
                              textAlign: startTextAlign,
                              textDirection: resolveTextDirection(
                                sectionSubtitle,
                                isRtl: isRtl,
                              ),
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                                color: brandAccent,
                              ),
                            ),
                          ],
                          if (resolvedEntity != null &&
                              resolvedEntity.isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Container(
                              padding: const pw.EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: pw.BoxDecoration(
                                color: brandAccent,
                                borderRadius: pw.BorderRadius.circular(4),
                              ),
                              child: _buildLabelValueRow(
                                label: isRtl ? 'السائق' : 'Driver',
                                value: resolvedEntity,
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: pw.FontWeight.bold,
                                  color: brandPrimary,
                                ),
                              ),
                            ),
                          ],
                          pw.SizedBox(height: 3),
                          pw.Text(
                            isRtl
                                ? 'تقرير إحصائي معتمد من لوحة تحكم منصة اطلب'
                                : 'Official certified operational export from Otlob Platform',
                            textAlign: startTextAlign,
                            textDirection: direction,
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 12),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        _buildBrandMark(
                          brandAccent: brandAccent,
                          supportsArabic: supportsArabic,
                          logoImage: logoImage,
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          dateStr,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            color: PdfColors.grey300,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),

              // 2. Summary KPI bar
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: cardBg,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: borderColor, width: 0.8),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    if (resolvedEntity != null && resolvedEntity.isNotEmpty)
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: pw.BoxDecoration(
                          color: brandPrimary,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: _buildLabelValueRow(
                          label: isRtl ? 'اسم السائق' : 'Driver',
                          value: resolvedEntity,
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.0,
                            color: PdfColors.grey400,
                          ),
                          valueStyle: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: brandAccent,
                          ),
                        ),
                      ),
                    _buildLabelValueRow(
                      label: isRtl ? 'إجمالي السجلات' : 'Total Records',
                      value: '${section.rows.length}',
                      isRtl: isRtl,
                      labelStyle: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: brandPrimary,
                      ),
                    ),
                    _buildLabelValueRow(
                      label: isRtl ? 'عدد الأعمدة' : 'Columns',
                      value: '${section.headers.length}',
                      isRtl: isRtl,
                      labelStyle: pw.TextStyle(
                        fontSize: 9.5,
                        color: PdfColors.grey700,
                      ),
                    ),
                    _buildLabelValueRow(
                      label: isRtl ? 'حالة التقرير' : 'Status',
                      value: isRtl ? 'مكتمل ومعتمد' : 'Certified Complete',
                      isRtl: isRtl,
                      labelStyle: pw.TextStyle(
                        fontSize: 9.5,
                        color: PdfColors.green800,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),

              // 3. High-Quality Directional Data Table
              if (section.rows.isEmpty)
                pw.Container(
                  padding: const pw.EdgeInsets.all(24),
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    color: bgZebra,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: borderColor, width: 0.5),
                  ),
                  child: pw.Text(
                    isRtl
                        ? 'لا توجد بيانات متاحة في هذا القسم'
                        : 'No data records available in this section',
                    textDirection: direction,
                    style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
                  ),
                )
              else
                _buildDirectionalTable(
                  context: context,
                  headers: section.headers,
                  rows: tableRows,
                  isRtl: isRtl,
                  brandPrimary: brandPrimary,
                  borderColor: borderColor,
                  bgZebra: bgZebra,
                  columnWidths: _buildTableColumnWidths(section.headers),
                  headerFontSize: section.headers.length > 8 ? 7.8 : 8.5,
                  cellFontSize: section.headers.length > 8 ? 7.8 : 8.5,
                  cellPadding:
                      const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                  highlightLastRowAsTotal: totalRow != null,
                  totalRowBg: totalRowBg,
                ),
            ];
          },
        ),
      );
    }

    return doc.save();
  }

  /// Specialized Executive PDF report for a Driver Shift with all individual
  /// orders, driver manager commission, delivery fee, platform profit,
  /// pickup/delivery times, and executive KPI summary cards.
  static Future<void> exportDriverShiftPdfReport({
    required BuildContext context,
    required String driverName,
    String? driverPhone,
    String? zoneName,
    required String shiftTitle,
    required DateTime shiftDate,
    DateTime? startTime,
    DateTime? endTime,
    required List<DriverShiftOrderExportData> orders,
    bool? isRtl,
  }) async {
    final resolvedRtl = _resolveIsRtl(context, isRtl);
    final shareOrigin = _resolveShareOrigin(context);
    final bytes = await buildDriverShiftPdfBytes(
      driverName: driverName,
      driverPhone: driverPhone,
      zoneName: zoneName,
      shiftTitle: shiftTitle,
      shiftDate: shiftDate,
      startTime: startTime,
      endTime: endTime,
      orders: orders,
      isRtl: resolvedRtl,
    );

    final safeDriver = driverName.replaceAll(RegExp(r'[^\w]+'), '_');
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'shift_report_${safeDriver}_$stamp.pdf',
      bounds: shareOrigin,
    );
  }

  static Future<Uint8List> buildDriverShiftPdfBytes({
    required String driverName,
    String? driverPhone,
    String? zoneName,
    required String shiftTitle,
    required DateTime shiftDate,
    DateTime? startTime,
    DateTime? endTime,
    required List<DriverShiftOrderExportData> orders,
    bool isRtl = true,
    pw.Font? baseFont,
    pw.Font? boldFontOverride,
    Uint8List? logoBytes,
  }) async {
    final doc = pw.Document();

    final fonts = await _loadPdfFonts(
      baseFont: baseFont,
      boldFontOverride: boldFontOverride,
    );
    final logoImage = await _loadBrandLogo(logoBytesOverride: logoBytes);
    final font = fonts.base;
    final boldFont = fonts.bold;
    final supportsArabic = font is pw.TtfFont;

    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final startTextAlign = isRtl ? pw.TextAlign.right : pw.TextAlign.left;
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final shiftDateStr = DateFormat('yyyy-MM-dd').format(shiftDate);
    final timeFormat = DateFormat('hh:mm a');

    // Totals calculations
    final totalDeliveryFees =
        orders.fold<double>(0.0, (s, o) => s + o.deliveryFee);
    final totalManagerCommission =
        orders.fold<double>(0.0, (s, o) => s + o.driverManagerCommission);
    final totalPlatformProfit =
        orders.fold<double>(0.0, (s, o) => s + o.platformProfit);
    final totalDriverEarnings =
        orders.fold<double>(0.0, (s, o) => s + o.driverEarnings);
    final orderCount = orders.length;

    final brandPrimary = PdfColor.fromInt(0xFF0F172A); // Dark Slate
    final brandAccent = PdfColor.fromInt(0xFFE5A93C); // Otlob Gold
    final bgZebra = PdfColor.fromInt(0xFFF8FAFC);
    final borderColor = PdfColor.fromInt(0xFFE2E8F0);
    final cardBg = PdfColor.fromInt(0xFFF1F5F9);

    final currency = isRtl ? 'ج.م' : 'EGP';

    final headers = <String>[
      isRtl ? 'رقم الطلب' : 'Order #',
      isRtl ? 'الاستلام' : 'Pickup',
      isRtl ? 'التسليم' : 'Delivered',
      isRtl ? 'رسوم التوصيل' : 'Delivery Fee',
      isRtl ? 'مسؤول السائقين' : 'Manager Share',
      isRtl ? 'أرباح المنصة' : 'Platform',
      isRtl ? 'أرباح السائق' : 'Driver',
    ];

    final tableRows = <List<String>>[
      for (final o in orders)
        [
          o.orderNumber,
          o.pickedUpAt != null ? timeFormat.format(o.pickedUpAt!) : '-',
          o.actualDeliveryTime != null
              ? timeFormat.format(o.actualDeliveryTime!)
              : '-',
          '${o.deliveryFee.toStringAsFixed(1)} $currency',
          '${o.driverManagerCommission.toStringAsFixed(1)} $currency',
          '${o.platformProfit.toStringAsFixed(1)} $currency',
          '${o.driverEarnings.toStringAsFixed(1)} $currency',
        ],
      // Totals Row
      [
        isRtl ? 'الإجمالي العام' : 'Total',
        '-',
        '-',
        '${totalDeliveryFees.toStringAsFixed(1)} $currency',
        '${totalManagerCommission.toStringAsFixed(1)} $currency',
        '${totalPlatformProfit.toStringAsFixed(1)} $currency',
        '${totalDriverEarnings.toStringAsFixed(1)} $currency',
      ],
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          textDirection: direction,
          margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        ),
        footer: (pw.Context ctx) => _buildPageFooter(
          ctx: ctx,
          caption: isRtl
              ? 'منصة اطلب - تقرير أداء الوردية وإحصائيات العمليات'
              : 'Otlob Platform - Driver Shift Performance Report',
          isRtl: isRtl,
          borderColor: borderColor,
        ),
        build: (pw.Context context) {
          return [
            // 1. Top Executive Banner
            pw.Container(
              decoration: pw.BoxDecoration(
                color: brandPrimary,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          isRtl
                              ? 'تقرير أداء الوردية وحسابات التوصيل'
                              : 'Shift Performance & Delivery Report',
                          textAlign: startTextAlign,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          isRtl
                              ? 'تفاصيل الطلبات، العمولات، وأرباح المنصة ومسؤول السائقين'
                              : 'Order details, commissions, platform profits & driver earnings',
                          textAlign: startTextAlign,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildBrandMark(
                        brandAccent: brandAccent,
                        supportsArabic: supportsArabic,
                        logoImage: logoImage,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        dateStr,
                        textDirection: pw.TextDirection.ltr,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey300,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            // 2. Driver & Shift Info Card
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: bgZebra,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: borderColor, width: 0.8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Driver Info (Start side: Right in RTL, Left in LTR)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildLabelValueRow(
                        label: isRtl ? 'السائق' : 'Driver',
                        value: driverName,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                      ),
                      if (driverPhone != null && driverPhone.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        _buildLabelValueRow(
                          label: isRtl ? 'الهاتف' : 'Phone',
                          value: driverPhone,
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                      if (zoneName != null && zoneName.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        _buildLabelValueRow(
                          label: isRtl ? 'النطاق / المنطقة' : 'Zone',
                          value: zoneName,
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ],
                  ),
                  // Shift Info (End side: Left in RTL, Right in LTR)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildLabelValueRow(
                        label: isRtl ? 'الوردية' : 'Shift',
                        value: shiftTitle,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      _buildLabelValueRow(
                        label: isRtl ? 'التاريخ' : 'Date',
                        value: shiftDateStr,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                      if (startTime != null && endTime != null) ...[
                        pw.SizedBox(height: 2),
                        _buildLabelValueRow(
                          label: isRtl ? 'الفترة' : 'Hours',
                          value:
                              '${timeFormat.format(startTime)} - ${timeFormat.format(endTime)}',
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),

            // 3. Metric KPI Cards (5 Cards in a Row)
            pw.Row(
              children: [
                _buildKpiCard(
                  title: isRtl ? 'إجمالي الطلبات' : 'Orders',
                  value: '$orderCount',
                  accentColor: PdfColors.blue800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'رسوم التوصيل' : 'Delivery Fees',
                  value: '${totalDeliveryFees.toStringAsFixed(1)} $currency',
                  accentColor: brandPrimary,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'مسؤول السائقين' : 'Manager Cut',
                  value:
                      '${totalManagerCommission.toStringAsFixed(1)} $currency',
                  accentColor: PdfColors.purple800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'أرباح المنصة' : 'Platform Profit',
                  value: '${totalPlatformProfit.toStringAsFixed(1)} $currency',
                  accentColor: PdfColors.green800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'مستحقات السائق' : 'Driver Earnings',
                  value: '${totalDriverEarnings.toStringAsFixed(1)} $currency',
                  accentColor: brandAccent,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
              ],
            ),
            pw.SizedBox(height: 18),

            // 4. Section Title
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  isRtl
                      ? 'بيان الطلبات المكتملة أثناء الوردية'
                      : 'Completed Shift Orders Breakdown',
                  textDirection: direction,
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: brandPrimary,
                  ),
                ),
                pw.Text(
                  '${orders.length} ${isRtl ? 'طلب مسلّم' : 'Delivered Orders'}',
                  textDirection: direction,
                  style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                ),
              ],
            ),
            pw.SizedBox(height: 8),

            // 5. Orders Breakdown Table
            if (orders.isEmpty)
              pw.Container(
                padding: const pw.EdgeInsets.all(24),
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: bgZebra,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderColor, width: 0.5),
                ),
                child: pw.Text(
                  isRtl
                      ? 'لم يتم تسليم أي طلبات خلال هذه الوردية'
                      : 'No delivered orders recorded in this shift',
                  textDirection: direction,
                  style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
                ),
              )
            else
              _buildDirectionalTable(
                context: context,
                headers: headers,
                rows: tableRows,
                isRtl: isRtl,
                brandPrimary: brandPrimary,
                borderColor: borderColor,
                bgZebra: bgZebra,
                headerFontSize: 9,
                cellFontSize: 8.5,
                highlightLastRowAsTotal: true,
                totalRowBg: PdfColor.fromInt(0xFFFDF6E7),
                cellAlignments: {
                  0: isRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
                  1: pw.Alignment.center,
                  2: pw.Alignment.center,
                  3: pw.Alignment.center,
                  4: pw.Alignment.center,
                  5: pw.Alignment.center,
                  6: pw.Alignment.center,
                },
              ),
          ];
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildKpiCard({
    required String title,
    required String value,
    required PdfColor accentColor,
    required PdfColor bgColor,
    required PdfColor borderColor,
    required bool isRtl,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: pw.BoxDecoration(
          color: bgColor,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: borderColor, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              title,
              textAlign: pw.TextAlign.center,
              textDirection: resolveTextDirection(title, isRtl: isRtl),
              style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
              maxLines: 1,
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              textAlign: pw.TextAlign.center,
              textDirection: resolveTextDirection(value, isRtl: isRtl),
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: accentColor,
              ),
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }

  static String buildMultiCsvContent(List<ExportSection> sections) {
    final buffer = StringBuffer('\uFEFF');
    for (var s = 0; s < sections.length; s++) {
      if (s > 0) buffer.writeln();
      final section = sections[s];
      buffer.writeln(_csvEscape('== ${section.title} =='));
      buffer.writeln(section.headers.map(_csvEscape).join(','));
      for (final row in section.rows) {
        final cells = List<String>.from(row);
        while (cells.length < section.headers.length) {
          cells.add('');
        }
        buffer.writeln(
          cells.take(section.headers.length).map(_csvEscape).join(','),
        );
      }
    }
    return buffer.toString();
  }

  static Future<void> exportSectionsCsv({
    required BuildContext context,
    required String title,
    required List<ExportSection> sections,
    required String filename,
  }) async {
    final shareOrigin = _resolveShareOrigin(context);
    final content = buildMultiCsvContent(sections);

    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${filename}_$stamp.csv');
    await file.writeAsString(content);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        title: title,
        subject: title,
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  static List<List<String>> _toPdfRows(
    List<List<String>> rows,
    int columnCount,
  ) {
    return rows.map((row) {
      final cells = List<String>.from(row);
      while (cells.length < columnCount) {
        cells.add('');
      }
      return cells.take(columnCount).toList();
    }).toList();
  }

  /// Specialized Executive PDF report for a Driver Settlement cycle
  static Future<void> exportDriverSettlementPdfReport({
    required BuildContext context,
    required String driverName,
    String? driverPhone,
    String? zoneName,
    required DateTime periodStart,
    required DateTime periodEnd,
    required double totalCollectedCash,
    required double totalReimbursed,
    required double totalDeliveryFees,
    required double netBalance,
    required List<DriverSettlementOrderExportData> orders,
    bool? isRtl,
  }) async {
    final resolvedRtl = _resolveIsRtl(context, isRtl);
    final shareOrigin = _resolveShareOrigin(context);
    final bytes = await buildDriverSettlementPdfBytes(
      driverName: driverName,
      driverPhone: driverPhone,
      zoneName: zoneName,
      periodStart: periodStart,
      periodEnd: periodEnd,
      totalCollectedCash: totalCollectedCash,
      totalReimbursed: totalReimbursed,
      totalDeliveryFees: totalDeliveryFees,
      netBalance: netBalance,
      orders: orders,
      isRtl: resolvedRtl,
    );

    final safeDriver = driverName.replaceAll(RegExp(r'[^\w]+'), '_');
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'driver_settlement_${safeDriver}_$stamp.pdf',
      bounds: shareOrigin,
    );
  }

  static Future<Uint8List> buildDriverSettlementPdfBytes({
    required String driverName,
    String? driverPhone,
    String? zoneName,
    required DateTime periodStart,
    required DateTime periodEnd,
    required double totalCollectedCash,
    required double totalReimbursed,
    required double totalDeliveryFees,
    required double netBalance,
    required List<DriverSettlementOrderExportData> orders,
    bool isRtl = true,
    pw.Font? baseFont,
    pw.Font? boldFontOverride,
    Uint8List? logoBytes,
  }) async {
    final doc = pw.Document();

    final fonts = await _loadPdfFonts(
      baseFont: baseFont,
      boldFontOverride: boldFontOverride,
    );
    final logoImage = await _loadBrandLogo(logoBytesOverride: logoBytes);
    final font = fonts.base;
    final boldFont = fonts.bold;
    final supportsArabic = font is pw.TtfFont;

    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final startTextAlign = isRtl ? pw.TextAlign.right : pw.TextAlign.left;
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final dateFormat = DateFormat('yyyy-MM-dd');

    final brandPrimary = PdfColor.fromInt(0xFF0F172A);
    final brandAccent = PdfColor.fromInt(0xFFE5A93C);
    final bgZebra = PdfColor.fromInt(0xFFF8FAFC);
    final borderColor = PdfColor.fromInt(0xFFE2E8F0);
    final cardBg = PdfColor.fromInt(0xFFF1F5F9);
    final currency = isRtl ? 'ج.م' : 'EGP';

    final headers = <String>[
      isRtl ? 'رقم الطلب' : 'Order #',
      isRtl ? 'تاريخ التسوية' : 'Date',
      isRtl ? 'قيمة الطلب' : 'Subtotal',
      isRtl ? 'مستردات الشراء (+)' : 'Reimbursed (+)',
      isRtl ? 'نقدية محصلة (-)' : 'Collected (-)',
      isRtl ? 'رسوم التوصيل (+)' : 'Delivery (+)',
      isRtl ? 'الصافي' : 'Net',
    ];

    final totalSubtotal =
        orders.fold<double>(0.0, (s, o) => s + o.subtotal);

    final tableRows = <List<String>>[
      for (final o in orders)
        [
          o.orderNumber,
          dateFormat.format(o.settledAt),
          '${o.subtotal.toStringAsFixed(1)} $currency',
          '${o.reimbursedAmount.toStringAsFixed(1)} $currency',
          '${o.collectedCash.toStringAsFixed(1)} $currency',
          '${o.deliveryFee.toStringAsFixed(1)} $currency',
          '${o.netAmount.toStringAsFixed(1)} $currency',
        ],
      [
        isRtl ? 'الإجمالي العام' : 'Total',
        '-',
        '${totalSubtotal.toStringAsFixed(1)} $currency',
        '${totalReimbursed.toStringAsFixed(1)} $currency',
        '${totalCollectedCash.toStringAsFixed(1)} $currency',
        '${totalDeliveryFees.toStringAsFixed(1)} $currency',
        '${netBalance.toStringAsFixed(1)} $currency',
      ],
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          textDirection: direction,
          margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        ),
        footer: (pw.Context ctx) => _buildPageFooter(
          ctx: ctx,
          caption: isRtl
              ? 'منصة اطلب - كشف تسوية حساب السائق المعتمد'
              : 'Otlob Platform - Certified Driver Settlement Statement',
          isRtl: isRtl,
          borderColor: borderColor,
        ),
        build: (pw.Context context) {
          return [
            pw.Container(
              decoration: pw.BoxDecoration(
                color: brandPrimary,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          isRtl
                              ? 'كشف تسوية حساب السائق المالي'
                              : 'Driver Financial Settlement Statement',
                          textAlign: startTextAlign,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          isRtl
                              ? 'بيان المبالغ المحصلة والمستردة وأجور التوصيل وصافي الحساب'
                              : 'Summary of collections, reimbursements, delivery fees & balance',
                          textAlign: startTextAlign,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildBrandMark(
                        brandAccent: brandAccent,
                        supportsArabic: supportsArabic,
                        logoImage: logoImage,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        dateStr,
                        textDirection: pw.TextDirection.ltr,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColors.grey300,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),

            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: bgZebra,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: borderColor, width: 0.8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildLabelValueRow(
                        label: isRtl ? 'السائق' : 'Driver',
                        value: driverName,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 11,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                      ),
                      if (driverPhone != null && driverPhone.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        _buildLabelValueRow(
                          label: isRtl ? 'الهاتف' : 'Phone',
                          value: driverPhone,
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                      if (zoneName != null && zoneName.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        _buildLabelValueRow(
                          label: isRtl ? 'المنطقة' : 'Zone',
                          value: zoneName,
                          isRtl: isRtl,
                          labelStyle: pw.TextStyle(
                            fontSize: 9.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        '${isRtl ? 'فترة التسوية' : 'Settlement Period'}:',
                        textDirection: direction,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${dateFormat.format(periodStart)} - ${dateFormat.format(periodEnd)}',
                        textDirection: pw.TextDirection.ltr,
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),

            pw.Row(
              children: [
                _buildKpiCard(
                  title: isRtl ? 'إجمالي الطلبات' : 'Orders',
                  value: '${orders.length}',
                  accentColor: PdfColors.blue800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl
                      ? 'نقدية مستردة للمتجر (+)'
                      : 'Store Reimbursed (+)',
                  value: '${totalReimbursed.toStringAsFixed(1)} $currency',
                  accentColor: PdfColors.green800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl
                      ? 'رسوم التوصيل المستحقة (+)'
                      : 'Delivery Fees (+)',
                  value: '${totalDeliveryFees.toStringAsFixed(1)} $currency',
                  accentColor: brandAccent,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl
                      ? 'نقدية محصلة من العملاء (-)'
                      : 'Cash Collected (-)',
                  value: '${totalCollectedCash.toStringAsFixed(1)} $currency',
                  accentColor: PdfColors.orange800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl
                      ? (netBalance <= 0 ? 'مستحق للمنصة' : 'مستحق للسائق')
                      : 'Net Balance',
                  value: '${netBalance.abs().toStringAsFixed(1)} $currency',
                  accentColor:
                      netBalance <= 0 ? PdfColors.red800 : PdfColors.green800,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
              ],
            ),
            pw.SizedBox(height: 18),

            pw.Align(
              alignment:
                  isRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
              child: pw.Text(
                isRtl
                    ? 'تفاصيل الطلبات المشمولة في دورة التسوية'
                    : 'Settlement Orders Breakdown',
                textAlign: startTextAlign,
                textDirection: direction,
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: brandPrimary,
                ),
              ),
            ),
            pw.SizedBox(height: 8),

            if (orders.isEmpty)
              pw.Container(
                padding: const pw.EdgeInsets.all(24),
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: bgZebra,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderColor, width: 0.5),
                ),
                child: pw.Text(
                  isRtl
                      ? 'لا توجد طلبات في هذه الدورة'
                      : 'No orders in this settlement cycle',
                  textDirection: direction,
                  style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
                ),
              )
            else
              _buildDirectionalTable(
                context: context,
                headers: headers,
                rows: tableRows,
                isRtl: isRtl,
                brandPrimary: brandPrimary,
                borderColor: borderColor,
                bgZebra: bgZebra,
                headerFontSize: 9,
                cellFontSize: 8.5,
                highlightLastRowAsTotal: true,
                totalRowBg: PdfColor.fromInt(0xFFFDF6E7),
                cellAlignments: {
                  0: isRtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
                  1: pw.Alignment.center,
                  2: pw.Alignment.center,
                  3: pw.Alignment.center,
                  4: pw.Alignment.center,
                  5: pw.Alignment.center,
                  6: pw.Alignment.center,
                },
              ),
          ];
        },
      ),
    );

    return doc.save();
  }

  /// Generates and shares a comprehensive, print-ready PDF report containing
  /// executive KPI totals, an orders overview table with totals, and a full
  /// per-order detail card (customer, stores/branches, driver, items, payment,
  /// and full financial receipt) in Arabic (RTL) or English (LTR).
  static Future<void> exportDetailedOrdersPdfReport({
    required BuildContext context,
    required String reportTitle,
    required String periodLabel,
    String? entityName,
    required List<DetailedOrderExportData> orders,
    required bool isVendorScoped,
    bool? isRtl,
    String filenamePrefix = 'daily_orders_report',
  }) async {
    final resolvedRtl = _resolveIsRtl(context, isRtl);
    final shareOrigin = _resolveShareOrigin(context);
    final bytes = await buildDetailedOrdersPdfBytes(
      reportTitle: reportTitle,
      periodLabel: periodLabel,
      entityName: entityName,
      orders: orders,
      isVendorScoped: isVendorScoped,
      isRtl: resolvedRtl,
    );

    final safePrefix = filenamePrefix.replaceAll(RegExp(r'[^\w]+'), '_');
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${safePrefix}_$stamp.pdf',
      bounds: shareOrigin,
    );
  }

  static Future<Uint8List> buildDetailedOrdersPdfBytes({
    required String reportTitle,
    required String periodLabel,
    String? entityName,
    required List<DetailedOrderExportData> orders,
    required bool isVendorScoped,
    bool isRtl = true,
    pw.Font? baseFont,
    pw.Font? boldFontOverride,
    Uint8List? logoBytes,
  }) async {
    final doc = pw.Document();
    final fonts = await _loadPdfFonts(
      baseFont: baseFont,
      boldFontOverride: boldFontOverride,
    );
    final logoImage = await _loadBrandLogo(logoBytesOverride: logoBytes);
    final font = fonts.base;
    final boldFont = fonts.bold;
    final supportsArabic = font is pw.TtfFont;

    final direction = isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final startTextAlign = isRtl ? pw.TextAlign.right : pw.TextAlign.left;
    final currency = isRtl ? 'ج.م' : 'EGP';
    final moneyFmt = NumberFormat('#,##0.00', 'en_US');
    final generatedAt = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final timeFmt = DateFormat('hh:mm a', 'en_US');
    final dateTimeFmt = DateFormat('yyyy-MM-dd hh:mm a', 'en_US');

    final brandPrimary = PdfColor.fromInt(0xFF0F172A);
    final brandAccent = PdfColor.fromInt(0xFFE5A93C);
    final bgZebra = PdfColor.fromInt(0xFFF8FAFC);
    final borderColor = PdfColor.fromInt(0xFFE2E8F0);
    final cardBg = PdfColor.fromInt(0xFFF1F5F9);
    final softGoldBg = PdfColor.fromInt(0xFFFDF6E7);
    final successColor = PdfColor.fromInt(0xFF047857);
    final dangerColor = PdfColor.fromInt(0xFFB91C1C);
    final warningColor = PdfColor.fromInt(0xFFB45309);
    final infoColor = PdfColor.fromInt(0xFF1D4ED8);

    String fmtMoney(double v) => '${moneyFmt.format(v)} $currency';
    String fmtRate(double rate) =>
        rate == rate.roundToDouble()
            ? '${rate.round()}%'
            : '${rate.toStringAsFixed(1)}%';

    // Aggregate totals across orders (excluding cancelled for financial revenue
    // KPIs where appropriate, while clearly reporting all order statuses).
    final totalOrders = orders.length;
    final deliveredCount =
        orders.where((o) => o.statusCode.toUpperCase() == 'DELIVERED').length;
    final cancelledCount = orders.where((o) {
      final st = o.statusCode.toUpperCase();
      return st == 'CANCELLED' || st == 'REJECTED';
    }).length;
    final activeCount = totalOrders - deliveredCount - cancelledCount;

    final nonCancelled = orders.where((o) {
      final st = o.statusCode.toUpperCase();
      return st != 'CANCELLED' && st != 'REJECTED';
    }).toList();

    final sumSubtotal =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.subtotal);
    final sumDeliveryFees =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.deliveryFee);
    final sumDiscounts = nonCancelled.fold<double>(
      0.0,
      (s, o) => s + o.discount + o.multiVendorDiscountAmount,
    );
    final sumGrandTotal =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.grandTotal);
    final sumCommission =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.platformCommission);
    final sumNetVendor =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.netVendorPayout);
    final sumDriverEarnings =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.driverEarnings);
    final sumManagerShare =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.driverManagerCommission);
    final sumDeliveryProfit =
        nonCancelled.fold<double>(0.0, (s, o) => s + o.platformDeliveryProfit);
    final sumPlatformTotalRevenue = sumCommission + sumDeliveryProfit;

    PdfColor statusTint(String code) {
      switch (code.toUpperCase()) {
        case 'DELIVERED':
          return successColor;
        case 'CANCELLED':
        case 'REJECTED':
          return dangerColor;
        case 'PENDING':
        case 'PENDING_PAYMENT':
        case 'LOOKING_FOR_DRIVER':
          return warningColor;
        default:
          return infoColor;
      }
    }

    // Overview table headers & rows
    final overviewHeaders = isVendorScoped
        ? <String>[
            isRtl ? 'رقم الطلب' : 'Order #',
            isRtl ? 'الوقت' : 'Time',
            isRtl ? 'الحالة' : 'Status',
            isRtl ? 'العميل' : 'Customer',
            isRtl ? 'السائق' : 'Driver',
            isRtl ? 'الدفع' : 'Payment',
            isRtl ? 'المنتجات' : 'Subtotal',
            isRtl ? 'العمولة' : 'Commission',
            isRtl ? 'صافي المتجر' : 'Net Payout',
          ]
        : <String>[
            isRtl ? 'رقم الطلب' : 'Order #',
            isRtl ? 'الوقت' : 'Time',
            isRtl ? 'النوع' : 'Type',
            isRtl ? 'الحالة' : 'Status',
            isRtl ? 'العميل' : 'Customer',
            isRtl ? 'المتجر' : 'Store(s)',
            isRtl ? 'السائق' : 'Driver',
            isRtl ? 'المنتجات' : 'Subtotal',
            isRtl ? 'التوصيل' : 'Delivery',
            isRtl ? 'الإجمالي' : 'Total',
          ];

    final overviewRows = <List<String>>[
      for (final o in orders)
        if (isVendorScoped)
          [
            o.orderNumber,
            o.createdAt != null ? timeFmt.format(o.createdAt!.toLocal()) : '-',
            o.statusLabel,
            o.customerName,
            (o.driverNames?.isNotEmpty ?? false) ? o.driverNames! : '-',
            o.paymentMethodLabel,
            moneyFmt.format(o.subtotal),
            moneyFmt.format(o.platformCommission),
            moneyFmt.format(o.netVendorPayout),
          ]
        else
          [
            o.orderNumber,
            o.createdAt != null ? timeFmt.format(o.createdAt!.toLocal()) : '-',
            o.orderTypeLabel,
            o.statusLabel,
            o.customerName,
            o.storeNames.isNotEmpty ? o.storeNames : '-',
            (o.driverNames?.isNotEmpty ?? false) ? o.driverNames! : '-',
            moneyFmt.format(o.subtotal),
            moneyFmt.format(o.deliveryFee),
            moneyFmt.format(o.grandTotal),
          ],
      if (orders.isNotEmpty)
        if (isVendorScoped)
          [
            isRtl ? 'الإجمالي (غير الملغاة)' : 'Total (Active/Done)',
            '$totalOrders',
            '$deliveredCount ${isRtl ? 'مكتمل' : 'done'}',
            '-',
            '-',
            '-',
            moneyFmt.format(sumSubtotal),
            moneyFmt.format(sumCommission),
            moneyFmt.format(sumNetVendor),
          ]
        else
          [
            isRtl ? 'الإجمالي (غير الملغاة)' : 'Total (Active/Done)',
            '$totalOrders',
            '-',
            '$deliveredCount ${isRtl ? 'مكتمل' : 'done'}',
            '-',
            '-',
            '-',
            moneyFmt.format(sumSubtotal),
            moneyFmt.format(sumDeliveryFees),
            moneyFmt.format(sumGrandTotal),
          ],
    ];

    pw.Widget buildReceiptLine(
      String label,
      String value, {
      bool bold = false,
      PdfColor? valueColor,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              label,
              textDirection: direction,
              style: pw.TextStyle(
                fontSize: bold ? 8.5 : 7.8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: bold ? brandPrimary : PdfColors.grey700,
              ),
            ),
            pw.Text(
              value,
              textDirection: resolveTextDirection(value, isRtl: isRtl),
              style: pw.TextStyle(
                fontSize: bold ? 9 : 7.8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: valueColor ?? (bold ? brandPrimary : PdfColors.grey900),
              ),
            ),
          ],
        ),
      );
    }

    pw.Widget buildOrderDetailCard(
      pw.Context ctx,
      DetailedOrderExportData o,
      int index,
    ) {
      final tint = statusTint(o.statusCode);
      final hasMvDiscount = o.multiVendorDiscountAmount > 0;
      final totalSavings = o.discount + o.multiVendorDiscountAmount;
      final hasAnyDiscount = totalSavings > 0;
      final grossDeliveryFee = o.deliveryFeeBeforeDiscount > 0
          ? o.deliveryFeeBeforeDiscount
          : (o.deliveryFee + o.multiVendorDiscountAmount);
      final totalBeforeDiscount = o.grandTotal + totalSavings;

      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 10),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: borderColor, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Card Header
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              decoration: pw.BoxDecoration(
                color: bgZebra,
                borderRadius: const pw.BorderRadius.only(
                  topLeft: pw.Radius.circular(7),
                  topRight: pw.Radius.circular(7),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: pw.BoxDecoration(
                          color: brandPrimary,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          '#${index + 1}',
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: brandAccent,
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 6),
                      pw.Text(
                        o.orderNumber,
                        textDirection: pw.TextDirection.ltr,
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                      ),
                      pw.SizedBox(width: 6),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: pw.BoxDecoration(
                          color: cardBg,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          o.orderTypeLabel,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      if (o.createdAt != null)
                        pw.Text(
                          dateTimeFmt.format(o.createdAt!.toLocal()),
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(
                            fontSize: 7.5,
                            color: PdfColors.grey700,
                          ),
                        ),
                      pw.SizedBox(width: 8),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white,
                          borderRadius: pw.BorderRadius.circular(10),
                          border: pw.Border.all(color: tint, width: 0.8),
                        ),
                        child: pw.Text(
                          o.statusLabel,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: tint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.Container(height: 0.6, color: borderColor),

            // Card Body
            pw.Padding(
              padding: const pw.EdgeInsets.all(10),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  // Parties & Logistics Metadata Row
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            _buildLabelValueRow(
                              label: isRtl ? 'العميل' : 'Customer',
                              value: o.customerPhone != null &&
                                      o.customerPhone!.isNotEmpty
                                  ? '${o.customerName} (${o.customerPhone})'
                                  : o.customerName,
                              isRtl: isRtl,
                              labelStyle: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: brandPrimary,
                              ),
                              valueStyle: const pw.TextStyle(
                                fontSize: 8,
                                color: PdfColors.grey800,
                              ),
                            ),
                            if (o.storeNames.isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'المتجر' : 'Store(s)',
                                value: o.storeNames,
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: brandPrimary,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                            if (o.pickupAddress != null &&
                                o.pickupAddress!.isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'نقطة الاستلام' : 'Pickup',
                                value: o.pickupAddress!,
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 7.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 7.8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                            if (o.deliveryAddress != null &&
                                o.deliveryAddress!.isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'عنوان التوصيل' : 'Delivery Addr',
                                value: o.deliveryAddress!,
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 7.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 7.8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            _buildLabelValueRow(
                              label: isRtl ? 'السائق' : 'Driver',
                              value: (o.driverNames?.isNotEmpty ?? false)
                                  ? (o.driverPhone != null &&
                                          o.driverPhone!.isNotEmpty
                                      ? '${o.driverNames} (${o.driverPhone})'
                                      : o.driverNames!)
                                  : (isRtl ? 'غير معين' : 'Unassigned'),
                              isRtl: isRtl,
                              labelStyle: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: brandPrimary,
                              ),
                              valueStyle: const pw.TextStyle(
                                fontSize: 8,
                                color: PdfColors.grey800,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            _buildLabelValueRow(
                              label: isRtl ? 'طريقة الدفع' : 'Payment',
                              value:
                                  '${o.paymentMethodLabel} (${o.paymentStatusLabel})',
                              isRtl: isRtl,
                              labelStyle: pw.TextStyle(
                                fontSize: 8,
                                fontWeight: pw.FontWeight.bold,
                                color: brandPrimary,
                              ),
                              valueStyle: const pw.TextStyle(
                                fontSize: 8,
                                color: PdfColors.grey800,
                              ),
                            ),
                            if (o.distanceKm != null && o.distanceKm! > 0) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'المسافة' : 'Distance',
                                value:
                                    '${o.distanceKm!.toStringAsFixed(1)} ${isRtl ? 'كم' : 'km'}',
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 7.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 7.8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                            if (o.deliveredAt != null) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'وقت التسليم' : 'Delivered At',
                                value: dateTimeFmt
                                    .format(o.deliveredAt!.toLocal()),
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 7.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 7.8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                            if (o.vehicleTypeLabel != null &&
                                o.vehicleTypeLabel!.isNotEmpty) ...[
                              pw.SizedBox(height: 2),
                              _buildLabelValueRow(
                                label: isRtl ? 'المركبة' : 'Vehicle',
                                value: o.vehicleTypeLabel!,
                                isRtl: isRtl,
                                labelStyle: pw.TextStyle(
                                  fontSize: 7.8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                                valueStyle: const pw.TextStyle(
                                  fontSize: 7.8,
                                  color: PdfColors.grey800,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Multi-vendor portions breakdown (for Admin multi-vendor orders)
                  if (!isVendorScoped && o.vendorPortions.length > 1) ...[
                    pw.SizedBox(height: 6),
                    _buildDirectionalTable(
                      context: ctx,
                      isRtl: isRtl,
                      brandPrimary: PdfColor.fromInt(0xFF334155),
                      borderColor: borderColor,
                      bgZebra: bgZebra,
                      headerFontSize: 7.5,
                      cellFontSize: 7.4,
                      headerHeight: 19,
                      cellHeight: 17,
                      cellPadding: const pw.EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      headers: [
                        isRtl ? 'المتجر / الفرع' : 'Store / Branch',
                        isRtl ? 'الحالة' : 'Status',
                        isRtl ? 'المبيعات' : 'Subtotal',
                        isRtl ? 'العمولة' : 'Commission',
                        isRtl ? 'صافي المتجر' : 'Net Store',
                      ],
                      rows: [
                        for (final p in o.vendorPortions)
                          [
                            p.branchName != null && p.branchName!.isNotEmpty
                                ? '${p.storeName} (${p.branchName})'
                                : p.storeName,
                            p.status,
                            fmtMoney(p.subtotal),
                            p.isContracted
                                ? '${fmtMoney(p.commissionAmount)} (${fmtRate(p.commissionRate)})'
                                : (isRtl ? 'غير متعاقد (0)' : 'Non-contracted (0)'),
                            fmtMoney(p.netPayout),
                          ],
                      ],
                    ),
                  ],

                  // Order Items Table (Standard orders)
                  if (o.items.isNotEmpty) ...[
                    pw.SizedBox(height: 6),
                    _buildDirectionalTable(
                      context: ctx,
                      isRtl: isRtl,
                      brandPrimary: PdfColor.fromInt(0xFF1E293B),
                      borderColor: borderColor,
                      bgZebra: bgZebra,
                      headerFontSize: 7.5,
                      cellFontSize: 7.5,
                      headerHeight: 19,
                      cellHeight: 17,
                      cellPadding: const pw.EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      columnWidths: const {
                        0: pw.FlexColumnWidth(3.4),
                        1: pw.FlexColumnWidth(0.7),
                        2: pw.FlexColumnWidth(1.2),
                        3: pw.FlexColumnWidth(1.3),
                      },
                      cellAlignments: {
                        0: isRtl
                            ? pw.Alignment.centerRight
                            : pw.Alignment.centerLeft,
                        1: pw.Alignment.center,
                        2: pw.Alignment.center,
                        3: pw.Alignment.center,
                      },
                      headers: [
                        isRtl ? 'المنتج / التفاصيل' : 'Item / Details',
                        isRtl ? 'الكمية' : 'Qty',
                        isRtl ? 'سعر الوحدة' : 'Unit Price',
                        isRtl ? 'الإجمالي' : 'Line Total',
                      ],
                      rows: [
                        for (final item in o.items)
                          [
                            () {
                              final parts = <String>[item.name];
                              if (item.variantName != null &&
                                  item.variantName!.isNotEmpty) {
                                parts.add('(${item.variantName})');
                              }
                              if (item.options.isNotEmpty) {
                                parts.add('[${item.options.join(', ')}]');
                              }
                              if (!isVendorScoped &&
                                  o.vendorPortions.length > 1 &&
                                  item.storeName != null &&
                                  item.storeName!.isNotEmpty) {
                                parts.add('- ${item.storeName}');
                              }
                              if (item.isRejected) {
                                parts.add(isRtl ? '(مرفوض)' : '(Rejected)');
                              }
                              if (item.specialRequest != null &&
                                  item.specialRequest!.isNotEmpty) {
                                parts.add(
                                  '${isRtl ? 'ملاحظة' : 'Note'}: ${item.specialRequest}',
                                );
                              }
                              return parts.join(' ');
                            }(),
                            '${item.quantity}',
                            fmtMoney(item.unitPrice),
                            fmtMoney(item.totalPrice),
                          ],
                      ],
                    ),
                  ] else if (o.itemDetails != null &&
                      o.itemDetails!.isNotEmpty) ...[
                    pw.SizedBox(height: 6),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        color: bgZebra,
                        borderRadius: pw.BorderRadius.circular(5),
                        border: pw.Border.all(color: borderColor, width: 0.5),
                      ),
                      child: _buildLabelValueRow(
                        label: isRtl ? 'تفاصيل الطلب' : 'Order Details',
                        value: o.itemDetails!,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 7.8,
                          fontWeight: pw.FontWeight.bold,
                          color: brandPrimary,
                        ),
                        valueStyle: const pw.TextStyle(
                          fontSize: 7.8,
                          color: PdfColors.grey800,
                        ),
                      ),
                    ),
                  ],

                  // Financial Breakdown Box
                  pw.SizedBox(height: 7),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: pw.BoxDecoration(
                      color: softGoldBg,
                      borderRadius: pw.BorderRadius.circular(6),
                      border: pw.Border.all(
                        color: PdfColor.fromInt(0xFFEED39A),
                        width: 0.6,
                      ),
                    ),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        // Left/Start column: Customer Receipt / Order Totals
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                            children: [
                              if (o.subtotal > 0)
                                buildReceiptLine(
                                  isRtl ? 'المجموع الفرعي' : 'Items Subtotal',
                                  fmtMoney(o.subtotal),
                                ),
                              if (!isVendorScoped) ...[
                                if (hasMvDiscount) ...[
                                  buildReceiptLine(
                                    isRtl
                                        ? 'التوصيل (قبل الخصم)'
                                        : 'Delivery (Before Discount)',
                                    fmtMoney(grossDeliveryFee),
                                  ),
                                  buildReceiptLine(
                                    o.multiVendorDiscountPercent > 0
                                        ? (isRtl
                                            ? 'خصم المتاجر المتعددة (${fmtRate(o.multiVendorDiscountPercent)})'
                                            : 'Multi-Vendor Discount (${fmtRate(o.multiVendorDiscountPercent)})')
                                        : (isRtl
                                            ? 'خصم المتاجر المتعددة'
                                            : 'Multi-Vendor Discount'),
                                    '-${fmtMoney(o.multiVendorDiscountAmount)}',
                                    valueColor: successColor,
                                  ),
                                  buildReceiptLine(
                                    isRtl
                                        ? 'التوصيل (بعد الخصم)'
                                        : 'Delivery (After Discount)',
                                    fmtMoney(o.deliveryFee),
                                    bold: true,
                                  ),
                                ] else if (o.deliveryFee > 0)
                                  buildReceiptLine(
                                    isRtl ? 'رسوم التوصيل' : 'Delivery Fee',
                                    fmtMoney(o.deliveryFee),
                                  ),
                                if (o.serviceFee > 0)
                                  buildReceiptLine(
                                    isRtl ? 'رسوم الخدمة' : 'Service Fee',
                                    fmtMoney(o.serviceFee),
                                  ),
                                if (o.tax > 0)
                                  buildReceiptLine(
                                    isRtl ? 'الضريبة' : 'Tax',
                                    fmtMoney(o.tax),
                                  ),
                                if (o.driverBonusFee > 0)
                                  buildReceiptLine(
                                    isRtl ? 'حافز السائق' : 'Driver Bonus',
                                    fmtMoney(o.driverBonusFee),
                                  ),
                                if (o.discount > 0)
                                  buildReceiptLine(
                                    o.coinsUsed > 0
                                        ? (isRtl
                                            ? 'خصم العملات (${o.coinsUsed})'
                                            : 'Coin Discount (${o.coinsUsed})')
                                        : (isRtl ? 'الخصم' : 'Discount'),
                                    '-${fmtMoney(o.discount)}',
                                    valueColor: successColor,
                                  ),
                                if (o.upfrontAmount > 0)
                                  buildReceiptLine(
                                    isRtl ? 'المبلغ المقدم' : 'Upfront Paid',
                                    fmtMoney(o.upfrontAmount),
                                  ),
                                if (hasAnyDiscount)
                                  buildReceiptLine(
                                    isRtl
                                        ? 'الإجمالي قبل الخصم'
                                        : 'Total Before Discount',
                                    fmtMoney(totalBeforeDiscount),
                                  ),
                                buildReceiptLine(
                                  hasAnyDiscount
                                      ? (isRtl
                                          ? 'الإجمالي بعد الخصم'
                                          : 'Total After Discount')
                                      : (isRtl
                                          ? 'الإجمالي الكلي'
                                          : 'Grand Total'),
                                  fmtMoney(o.grandTotal),
                                  bold: true,
                                ),
                              ],
                            ],
                          ),
                        ),
                        pw.SizedBox(width: 14),
                        // Right/End column: Settlement Breakdown
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                            children: [
                              if (isVendorScoped) ...[
                                buildReceiptLine(
                                  isRtl ? 'إجمالي المتجر' : 'Store Subtotal',
                                  fmtMoney(o.subtotal),
                                ),
                                buildReceiptLine(
                                  isRtl ? 'عمولة المنصة' : 'Platform Commission',
                                  '-${fmtMoney(o.platformCommission)}',
                                  valueColor: dangerColor,
                                ),
                                buildReceiptLine(
                                  isRtl
                                      ? 'صافي مستحقات المتجر'
                                      : 'Net Store Payout',
                                  fmtMoney(o.netVendorPayout),
                                  bold: true,
                                  valueColor: successColor,
                                ),
                              ] else ...[
                                buildReceiptLine(
                                  isRtl ? 'عمولة المتاجر' : 'Vendor Commission',
                                  fmtMoney(o.platformCommission),
                                  valueColor: infoColor,
                                ),
                                buildReceiptLine(
                                  isRtl
                                      ? 'صافي مستحقات المتجر'
                                      : 'Net Store Payout',
                                  fmtMoney(o.netVendorPayout),
                                ),
                                buildReceiptLine(
                                  isRtl ? 'أرباح السائق' : 'Driver Earnings',
                                  fmtMoney(o.driverEarnings),
                                  valueColor: successColor,
                                ),
                                if (o.driverManagerCommission > 0)
                                  buildReceiptLine(
                                    isRtl
                                        ? 'نسبة مسؤول السائقين'
                                        : 'Manager Share',
                                    fmtMoney(o.driverManagerCommission),
                                  ),
                                buildReceiptLine(
                                  isRtl
                                      ? 'ربح المنصة من التوصيل'
                                      : 'Platform Delivery Profit',
                                  fmtMoney(o.platformDeliveryProfit),
                                  bold: true,
                                  valueColor: brandPrimary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Special Request & Cancel Reason
                  if ((o.specialRequest?.isNotEmpty ?? false) ||
                      (o.cancelReason?.isNotEmpty ?? false)) ...[
                    pw.SizedBox(height: 5),
                    if (o.specialRequest != null &&
                        o.specialRequest!.isNotEmpty)
                      _buildLabelValueRow(
                        label: isRtl ? 'ملاحظات العميل' : 'Special Request',
                        value: o.specialRequest!,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey700,
                        ),
                        valueStyle: const pw.TextStyle(
                          fontSize: 7.5,
                          color: PdfColors.grey800,
                        ),
                      ),
                    if (o.cancelReason != null &&
                        o.cancelReason!.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      _buildLabelValueRow(
                        label: isRtl ? 'سبب الإلغاء' : 'Cancel Reason',
                        value: o.cancelReason!,
                        isRtl: isRtl,
                        labelStyle: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: dangerColor,
                        ),
                        valueStyle: pw.TextStyle(
                          fontSize: 7.5,
                          color: dangerColor,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          textDirection: direction,
          margin: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        ),
        footer: (pw.Context ctx) => _buildPageFooter(
          ctx: ctx,
          caption: isRtl
              ? 'منصة اطلب - تقرير تفاصيل الطلبات ($periodLabel)'
              : 'Otlob Platform - Detailed Orders Report ($periodLabel)',
          isRtl: isRtl,
          borderColor: borderColor,
        ),
        build: (pw.Context ctx) {
          return [
            // 1. Branded Executive Header
            pw.Container(
              decoration: pw.BoxDecoration(
                color: brandPrimary,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          reportTitle,
                          textAlign: startTextAlign,
                          textDirection: direction,
                          style: pw.TextStyle(
                            fontSize: 15.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          entityName != null && entityName.isNotEmpty
                              ? '$entityName  |  $periodLabel'
                              : periodLabel,
                          textAlign: startTextAlign,
                          textDirection: resolveTextDirection(
                            entityName ?? periodLabel,
                            isRtl: isRtl,
                          ),
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            color: brandAccent,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildBrandMark(
                        brandAccent: brandAccent,
                        supportsArabic: supportsArabic,
                        logoImage: logoImage,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        generatedAt,
                        textDirection: pw.TextDirection.ltr,
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: PdfColors.grey300,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),

            // 2. Executive KPI Summary Grid
            pw.Row(
              children: [
                _buildKpiCard(
                  title: isRtl ? 'إجمالي الطلبات' : 'Total Orders',
                  value: '$totalOrders',
                  accentColor: brandPrimary,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'مكتملة' : 'Delivered',
                  value: '$deliveredCount',
                  accentColor: successColor,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'قيد التنفيذ' : 'Active',
                  value: '$activeCount',
                  accentColor: infoColor,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
                pw.SizedBox(width: 6),
                _buildKpiCard(
                  title: isRtl ? 'ملغاة / مرفوضة' : 'Cancelled',
                  value: '$cancelledCount',
                  accentColor: dangerColor,
                  bgColor: cardBg,
                  borderColor: borderColor,
                  isRtl: isRtl,
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            if (isVendorScoped)
              pw.Row(
                children: [
                  _buildKpiCard(
                    title: isRtl ? 'إجمالي المبيعات' : 'Total Sales',
                    value: fmtMoney(sumSubtotal),
                    accentColor: brandPrimary,
                    bgColor: softGoldBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'عمولة المنصة' : 'Commission',
                    value: fmtMoney(sumCommission),
                    accentColor: dangerColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'صافي مستحقات المتجر' : 'Net Store Payout',
                    value: fmtMoney(sumNetVendor),
                    accentColor: successColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                ],
              )
            else ...[
              pw.Row(
                children: [
                  _buildKpiCard(
                    title: isRtl ? 'إجمالي المبيعات' : 'Grand Total',
                    value: fmtMoney(sumGrandTotal),
                    accentColor: brandPrimary,
                    bgColor: softGoldBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'إجمالي التوصيل' : 'Delivery Fees',
                    value: fmtMoney(sumDeliveryFees),
                    accentColor: infoColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'إجمالي الخصومات' : 'Total Discounts',
                    value: fmtMoney(sumDiscounts),
                    accentColor: warningColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'أرباح المنصة' : 'Platform Revenue',
                    value: fmtMoney(sumPlatformTotalRevenue),
                    accentColor: successColor,
                    bgColor: softGoldBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Row(
                children: [
                  _buildKpiCard(
                    title: isRtl ? 'ربح المنصة من التوصيل' : 'Delivery Profit',
                    value: fmtMoney(sumDeliveryProfit),
                    accentColor: brandPrimary,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'عمولات المتاجر' : 'Vendor Commissions',
                    value: fmtMoney(sumCommission),
                    accentColor: infoColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'أرباح السائقين' : 'Drivers Earnings',
                    value: fmtMoney(sumDriverEarnings),
                    accentColor: successColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                  pw.SizedBox(width: 6),
                  _buildKpiCard(
                    title: isRtl ? 'نسبة مسؤولي السائقين' : 'Managers Share',
                    value: fmtMoney(sumManagerShare),
                    accentColor: warningColor,
                    bgColor: cardBg,
                    borderColor: borderColor,
                    isRtl: isRtl,
                  ),
                ],
              ),
            ],
            pw.SizedBox(height: 12),

            // 3. Empty State or Overview Table + Per-Order Detailed Breakdown
            if (orders.isEmpty)
              pw.Container(
                padding: const pw.EdgeInsets.all(24),
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  color: bgZebra,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: borderColor),
                ),
                child: pw.Text(
                  isRtl
                      ? 'لا توجد طلبات مسجلة في هذه الفترة'
                      : 'No orders recorded for this period',
                  textDirection: direction,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey600,
                  ),
                ),
              )
            else ...[
              pw.Text(
                isRtl ? 'ملخص جدول الطلبات' : 'Orders Overview Table',
                textAlign: startTextAlign,
                textDirection: direction,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: brandPrimary,
                ),
              ),
              pw.SizedBox(height: 5),
              _buildDirectionalTable(
                context: ctx,
                headers: overviewHeaders,
                rows: overviewRows,
                isRtl: isRtl,
                brandPrimary: brandPrimary,
                borderColor: borderColor,
                bgZebra: bgZebra,
                headerFontSize: 7.5,
                cellFontSize: 7.2,
                headerHeight: 22,
                cellHeight: 19,
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 3.5,
                  vertical: 3.5,
                ),
                highlightLastRowAsTotal: true,
                totalRowBg: softGoldBg,
              ),
              pw.SizedBox(height: 14),
              pw.Text(
                isRtl
                    ? 'تفاصيل كل طلب ($totalOrders)'
                    : 'Detailed Breakdown Per Order ($totalOrders)',
                textAlign: startTextAlign,
                textDirection: direction,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: brandPrimary,
                ),
              ),
              pw.SizedBox(height: 6),
              for (var i = 0; i < orders.length; i++)
                buildOrderDetailCard(ctx, orders[i], i),
            ],
          ];
        },
      ),
    );

    return doc.save();
  }
}

class _ExportFormatSheet extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _ExportFormatSheet({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: textColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.6)
                      : Colors.black54,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _FormatOption(
                    label: 'Excel (CSV)',
                    icon: LucideIcons.fileSpreadsheet,
                    color: Colors.green,
                    onTap: () =>
                        Navigator.pop(context, ExportFormat.excel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _FormatOption(
                    label: 'PDF',
                    icon: LucideIcons.fileText,
                    color: AppColors.error,
                    onTap: () => Navigator.pop(context, ExportFormat.pdf),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _FormatOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}