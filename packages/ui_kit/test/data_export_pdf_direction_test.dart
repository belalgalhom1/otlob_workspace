import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:pdf/widgets.dart' as pw;
import 'package:ui_kit/ui_kit.dart';

/// Inflates all `/FlateDecode` PDF content streams and returns their combined
/// ASCII text so tests can assert exact text positions (`Td` / `Tm` x-coords).
String _extractPdfStreamText(Uint8List pdfBytes) {
  final raw = String.fromCharCodes(pdfBytes);
  final buffer = StringBuffer();
  var searchFrom = 0;

  while (true) {
    final streamIdx = raw.indexOf('stream', searchFrom);
    if (streamIdx == -1) break;
    var dataStart = streamIdx + 6;
    if (dataStart < raw.length && raw.codeUnitAt(dataStart) == 13) {
      dataStart++;
    }
    if (dataStart < raw.length && raw.codeUnitAt(dataStart) == 10) {
      dataStart++;
    }
    final endIdx = raw.indexOf('endstream', dataStart);
    if (endIdx == -1) break;

    var dataEnd = endIdx;
    while (dataEnd > dataStart &&
        (raw.codeUnitAt(dataEnd - 1) == 10 ||
            raw.codeUnitAt(dataEnd - 1) == 13)) {
      dataEnd--;
    }

    final slice = pdfBytes.sublist(dataStart, dataEnd);
    try {
      final inflated = zlib.decode(slice);
      buffer.writeln(String.fromCharCodes(inflated));
    } catch (_) {
      // Non-deflated or binary font stream; ignore.
    }
    searchFrom = endIdx + 9;
  }
  return buffer.toString();
}

/// Computes the exact global page X coordinate of a literal ASCII PDF word
/// token (`x y Td [(TOKEN)]TJ`) by tracking the PDF `q` / `Q` / `cm` CTM stack.
double? _findTokenX(String streamText, String token) {
  final escaped = RegExp.escape(token);
  final opPattern = RegExp(
    '\\bq\\b'
    '|\\bQ\\b'
    '|(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+cm\\b'
    '|(-?\\d+(?:\\.\\d+)?)\\s+(-?\\d+(?:\\.\\d+)?)\\s+Td\\s*\\[\\($escaped\\)\\]\\s*TJ',
  );

  final txStack = <double>[0.0];
  for (final match in opPattern.allMatches(streamText)) {
    final full = match.group(0)!;
    if (full == 'q') {
      txStack.add(txStack.last);
    } else if (full == 'Q') {
      if (txStack.length > 1) txStack.removeLast();
    } else if (match.group(5) != null) {
      final dx = double.parse(match.group(5)!);
      txStack[txStack.length - 1] = txStack.last + dx;
    } else if (match.group(7) != null) {
      final localX = double.parse(match.group(7)!);
      return txStack.last + localX;
    }
  }
  return null;
}

void main() {
  group('DataExportService PDF direction helpers', () {
    test('orderTableColumnsForDirection reverses for RTL and preserves for LTR',
        () {
      const cols = ['Rank', 'Store', 'Orders', 'Revenue'];
      expect(
        DataExportService.orderTableColumnsForDirection(cols, isRtl: true),
        ['Revenue', 'Orders', 'Store', 'Rank'],
      );
      expect(
        DataExportService.orderTableColumnsForDirection(cols, isRtl: false),
        ['Rank', 'Store', 'Orders', 'Revenue'],
      );
    });

    test('remapColumnMapForDirection mirrors indices for RTL and keeps LTR',
        () {
      const widths = <int, double>{0: 38, 1: 150, 2: 80, 3: 100};
      expect(
        DataExportService.remapColumnMapForDirection(widths, 4, isRtl: true),
        {3: 38, 2: 150, 1: 80, 0: 100},
      );
      expect(
        DataExportService.remapColumnMapForDirection(widths, 4, isRtl: false),
        widths,
      );
    });

    test('resolveTextDirection shapes Arabic even in LTR and keeps phones/dates LTR in RTL',
        () {
      expect(
        DataExportService.resolveTextDirection('مطعم البشوات', isRtl: false),
        pw.TextDirection.rtl,
      );
      expect(
        DataExportService.resolveTextDirection('150.0 ج.م', isRtl: true),
        pw.TextDirection.rtl,
      );
      expect(
        DataExportService.resolveTextDirection('+201012345678', isRtl: true),
        pw.TextDirection.ltr,
      );
      expect(
        DataExportService.resolveTextDirection('2026-11-27 14:30', isRtl: true),
        pw.TextDirection.ltr,
      );
      expect(
        DataExportService.resolveTextDirection('-45.50 EGP', isRtl: true),
        pw.TextDirection.ltr,
      );
      expect(
        DataExportService.resolveTextDirection('ORD-1001', isRtl: true),
        pw.TextDirection.ltr,
      );
    });
  });

  group('DataExportService PDF geometric RTL vs LTR layout', () {
    test(
        'buildSectionsPdfBytes lays out Arabic RTL right-to-left and English LTR left-to-right',
        () async {
      const section = ExportSection(
        title: 'SEC_TITLE',
        headers: ['COL_FIRST', 'COL_MID', 'COL_LAST'],
        rows: [
          ['VAL_FIRST', 'VAL_MID', 'VAL_LAST'],
        ],
      );

      final rtlBytes = await DataExportService.buildSectionsPdfBytes(
        title: 'REPORT_TITLE',
        subtitle: 'SUB_LINE',
        sections: [section],
        isRtl: true,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );
      final ltrBytes = await DataExportService.buildSectionsPdfBytes(
        title: 'REPORT_TITLE',
        subtitle: 'SUB_LINE',
        sections: [section],
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );

      expect(String.fromCharCodes(rtlBytes.take(4)), '%PDF');
      expect(String.fromCharCodes(ltrBytes.take(4)), '%PDF');

      final rtlStream = _extractPdfStreamText(rtlBytes);
      final ltrStream = _extractPdfStreamText(ltrBytes);

      // Table columns in RTL: COL_FIRST is on the FAR RIGHT, COL_LAST on FAR LEFT.
      final rtlFirst = _findTokenX(rtlStream, 'COL_FIRST')!;
      final rtlMid = _findTokenX(rtlStream, 'COL_MID')!;
      final rtlLast = _findTokenX(rtlStream, 'COL_LAST')!;
      expect(rtlFirst, greaterThan(rtlMid));
      expect(rtlMid, greaterThan(rtlLast));

      final rtlValFirst = _findTokenX(rtlStream, 'VAL_FIRST')!;
      final rtlValMid = _findTokenX(rtlStream, 'VAL_MID')!;
      final rtlValLast = _findTokenX(rtlStream, 'VAL_LAST')!;
      expect(rtlValFirst, greaterThan(rtlValMid));
      expect(rtlValMid, greaterThan(rtlValLast));

      // Banner in RTL: title sits to the RIGHT of the OTLOB brand mark.
      final rtlTitleX = _findTokenX(rtlStream, 'REPORT_TITLE')!;
      final rtlBrandX = _findTokenX(rtlStream, 'OTLOB')!;
      expect(rtlTitleX, greaterThan(rtlBrandX));

      // Table columns in LTR: COL_FIRST is on the FAR LEFT, COL_LAST on FAR RIGHT.
      final ltrFirst = _findTokenX(ltrStream, 'COL_FIRST')!;
      final ltrMid = _findTokenX(ltrStream, 'COL_MID')!;
      final ltrLast = _findTokenX(ltrStream, 'COL_LAST')!;
      expect(ltrFirst, lessThan(ltrMid));
      expect(ltrMid, lessThan(ltrLast));

      final ltrValFirst = _findTokenX(ltrStream, 'VAL_FIRST')!;
      final ltrValMid = _findTokenX(ltrStream, 'VAL_MID')!;
      final ltrValLast = _findTokenX(ltrStream, 'VAL_LAST')!;
      expect(ltrValFirst, lessThan(ltrValMid));
      expect(ltrValMid, lessThan(ltrValLast));

      // Banner in LTR: title sits to the LEFT of the OTLOB brand mark.
      final ltrTitleX = _findTokenX(ltrStream, 'REPORT_TITLE')!;
      final ltrBrandX = _findTokenX(ltrStream, 'OTLOB')!;
      expect(ltrTitleX, lessThan(ltrBrandX));
    });

    test(
        'buildDriverShiftPdfBytes renders orders RTL for Arabic and LTR for English',
        () async {
      final orders = [
        DriverShiftOrderExportData(
          orderNumber: 'ORD_1001',
          pickedUpAt: DateTime(2026, 11, 27, 10, 15),
          actualDeliveryTime: DateTime(2026, 11, 27, 10, 45),
          deliveryFee: 30.0,
          driverManagerCommission: 3.0,
          platformProfit: 5.0,
          driverEarnings: 22.0,
        ),
      ];

      final rtlBytes = await DataExportService.buildDriverShiftPdfBytes(
        driverName: 'DRIVER_ALPHA',
        driverPhone: '+201012345678',
        zoneName: 'ZONE_CAIRO',
        shiftTitle: 'SHIFT_AM',
        shiftDate: DateTime(2026, 11, 27),
        startTime: DateTime(2026, 11, 27, 9, 0),
        endTime: DateTime(2026, 11, 27, 17, 0),
        orders: orders,
        isRtl: true,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );
      final ltrBytes = await DataExportService.buildDriverShiftPdfBytes(
        driverName: 'DRIVER_ALPHA',
        driverPhone: '+201012345678',
        zoneName: 'ZONE_CAIRO',
        shiftTitle: 'SHIFT_AM',
        shiftDate: DateTime(2026, 11, 27),
        startTime: DateTime(2026, 11, 27, 9, 0),
        endTime: DateTime(2026, 11, 27, 17, 0),
        orders: orders,
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );

      final rtlStream = _extractPdfStreamText(rtlBytes);
      final ltrStream = _extractPdfStreamText(ltrBytes);

      // In RTL, Order # (column 0) is on the far right (greater X than in LTR).
      final rtlOrderX = _findTokenX(rtlStream, 'ORD_1001')!;
      final ltrOrderX = _findTokenX(ltrStream, 'ORD_1001')!;
      expect(rtlOrderX, greaterThan(ltrOrderX));

      // In RTL, driver info sits on the right side (greater X than shift title).
      final rtlDriverX = _findTokenX(rtlStream, 'DRIVER_ALPHA')!;
      final rtlShiftX = _findTokenX(rtlStream, 'SHIFT_AM')!;
      expect(rtlDriverX, greaterThan(rtlShiftX));

      // In LTR, driver info sits on the left side (smaller X than shift title).
      final ltrDriverX = _findTokenX(ltrStream, 'DRIVER_ALPHA')!;
      final ltrShiftX = _findTokenX(ltrStream, 'SHIFT_AM')!;
      expect(ltrDriverX, lessThan(ltrShiftX));
    });

    test(
        'buildDriverSettlementPdfBytes renders orders RTL for Arabic and LTR for English',
        () async {
      final orders = [
        DriverSettlementOrderExportData(
          orderNumber: 'SET_2002',
          settledAt: DateTime(2026, 11, 27),
          subtotal: 200.0,
          reimbursedAmount: 50.0,
          collectedCash: 230.0,
          deliveryFee: 30.0,
          netAmount: -150.0,
        ),
      ];

      final rtlBytes = await DataExportService.buildDriverSettlementPdfBytes(
        driverName: 'DRIVER_BETA',
        driverPhone: '+201098765432',
        zoneName: 'ZONE_GIZA',
        periodStart: DateTime(2026, 11, 1),
        periodEnd: DateTime(2026, 11, 30),
        totalCollectedCash: 230.0,
        totalReimbursed: 50.0,
        totalDeliveryFees: 30.0,
        netBalance: -150.0,
        orders: orders,
        isRtl: true,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );
      final ltrBytes = await DataExportService.buildDriverSettlementPdfBytes(
        driverName: 'DRIVER_BETA',
        driverPhone: '+201098765432',
        zoneName: 'ZONE_GIZA',
        periodStart: DateTime(2026, 11, 1),
        periodEnd: DateTime(2026, 11, 30),
        totalCollectedCash: 230.0,
        totalReimbursed: 50.0,
        totalDeliveryFees: 30.0,
        netBalance: -150.0,
        orders: orders,
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
      );

      final rtlStream = _extractPdfStreamText(rtlBytes);
      final ltrStream = _extractPdfStreamText(ltrBytes);

      final rtlOrderX = _findTokenX(rtlStream, 'SET_2002')!;
      final ltrOrderX = _findTokenX(ltrStream, 'SET_2002')!;
      expect(rtlOrderX, greaterThan(ltrOrderX));

      final rtlDriverX = _findTokenX(rtlStream, 'DRIVER_BETA')!;
      final rtlPeriodX = _findTokenX(rtlStream, '2026-11-01')!;
      expect(rtlDriverX, greaterThan(rtlPeriodX));

      final ltrDriverX = _findTokenX(ltrStream, 'DRIVER_BETA')!;
      final ltrPeriodX = _findTokenX(ltrStream, '2026-11-01')!;
      expect(ltrDriverX, lessThan(ltrPeriodX));
    });

    test('renders real Arabic UTF-8 with TrueType font without error in RTL and LTR',
        () async {
      final regularFile = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
      final boldFile =
          File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf');
      if (!regularFile.existsSync() || !boldFile.existsSync()) {
        return;
      }

      final baseTtf =
          pw.Font.ttf(regularFile.readAsBytesSync().buffer.asByteData());
      final boldTtf =
          pw.Font.ttf(boldFile.readAsBytesSync().buffer.asByteData());

      final arSection = const ExportSection(
        title: 'أفضل المتاجر',
        headers: ['الترتيب', 'المتجر', 'الهاتف', 'الطلبات', 'الإيرادات'],
        rows: [
          ['1', 'مطعم البشوات', '+201012345678', '42', '1250.00 ج.م'],
        ],
      );
      final enSectionWithArabicName = const ExportSection(
        title: 'Top Stores',
        headers: ['Rank', 'Store', 'Phone', 'Orders', 'Revenue'],
        rows: [
          ['1', 'مطعم البشوات', '+201012345678', '42', '1250.00 EGP'],
        ],
      );

      final arPdf = await DataExportService.buildSectionsPdfBytes(
        title: 'تقرير التحليلات (27/11/2026)',
        sections: [arSection],
        isRtl: true,
        baseFont: baseTtf,
        boldFontOverride: boldTtf,
      );
      final enPdf = await DataExportService.buildSectionsPdfBytes(
        title: 'Analytics Report (27/11/2026)',
        sections: [enSectionWithArabicName],
        isRtl: false,
        baseFont: baseTtf,
        boldFontOverride: boldTtf,
      );

      expect(String.fromCharCodes(arPdf.take(4)), '%PDF');
      expect(String.fromCharCodes(enPdf.take(4)), '%PDF');
      expect(arPdf.length, greaterThan(1000));
      expect(enPdf.length, greaterThan(1000));
    });
  });

  group('DataExportService PDF per-section totals & brand logo', () {
    test('buildSectionTotalRow sums numeric columns accurately and skips non-summable columns', () {
      // Analytics Top Vendors table (rank in col 0 -> label goes in col 1)
      final vendorsTotal = DataExportService.buildSectionTotalRow(
        headers: const [
          'الترتيب',
          'المتجر',
          'الطلبات',
          'الإيرادات',
          'العمولة',
          'رصيد المحفظة',
          'أفضل منتج',
          'طلبات أفضل منتج',
        ],
        rows: const [
          ['1', 'متجر ألفا', '12', '1,200.50 ج.م', '120.05 ج.م', '500.00', 'بنادول', '7'],
          ['2', 'متجر بيتا', '8', '800.50 ج.م', '80.05 ج.م', '300.00', 'كريب', '5'],
        ],
        isRtl: true,
      );
      expect(vendorsTotal, [
        '-',
        'الإجمالي',
        '20',
        '2,001.00 ج.م',
        '200.10 ج.م',
        '800.00',
        '-',
        '12',
      ]);

      // Wallet transactions: sums Amount (including negatives), skips Balance After
      final walletTotal = DataExportService.buildSectionTotalRow(
        headers: const ['التاريخ', 'النوع', 'الوصف', 'المبلغ', 'الرصيد بعد'],
        rows: const [
          ['2026-12-01', 'إيداع', 'طلب #1', '250.00 ج.م', '250.00 ج.م'],
          ['2026-12-02', 'خصم', 'عمولة', '-45.50 ج.م', '204.50 ج.م'],
        ],
        isRtl: true,
      );
      expect(walletTotal, ['الإجمالي', '-', '-', '204.50 ج.م', '-']);

      // Fleet drivers: sums earnings/orders/hours, skips phone/status/acceptance %
      final driversTotal = DataExportService.buildSectionTotalRow(
        headers: const [
          '#',
          'Driver',
          'Phone',
          'Status',
          'Earnings',
          'Orders',
          'Online Hours',
          'Acceptance',
        ],
        rows: const [
          ['1', 'Ali', '+201012345678', 'Online', '150.50 EGP', '10', '5.5 h', '90%'],
          ['2', 'Omar', '+201098765432', 'Offline', '49.50 EGP', '4', '2.5 h', '80%'],
        ],
        isRtl: false,
      );
      expect(driversTotal, [
        '-',
        'Total',
        '-',
        '-',
        '200.00 EGP',
        '14',
        '8.0 h',
        '-',
      ]);

      // 2-column Key-Value summary table must NOT generate a nonsensical total row
      final kvTotal = DataExportService.buildSectionTotalRow(
        headers: const ['المؤشر', 'القيمة'],
        rows: const [
          ['إجمالي السائقين', '12'],
          ['إجمالي الأرباح', '5000 ج.م'],
        ],
        isRtl: true,
      );
      expect(kvTotal, isNull);
    });

    test('embeds Otlob logo image and renders per-section totals in all 3 PDF builders', () async {
      final logoFile = File('assets/otlob_logo.png');
      expect(logoFile.existsSync(), isTrue);
      final logoBytes = logoFile.readAsBytesSync();

      // 1. Multi-section PDF (each section gets its own totals row + logo)
      final sectionsPdf = await DataExportService.buildSectionsPdfBytes(
        title: 'Multi Section Report',
        sections: const [
          ExportSection(
            title: 'Orders Summary',
            headers: ['Store', 'Orders', 'Revenue'],
            rows: [
              ['Store A', '10', '100.00 EGP'],
              ['Store B', '15', '250.50 EGP'],
            ],
          ),
          ExportSection(
            title: 'Drivers Summary',
            headers: ['Rank', 'Driver', 'Orders', 'Earnings'],
            rows: [
              ['1', 'Driver A', '6', '120.00 EGP'],
              ['2', 'Driver B', '4', '80.00 EGP'],
            ],
          ),
        ],
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
        logoBytes: logoBytes,
      );
      final sectionsRaw = String.fromCharCodes(sectionsPdf);
      expect(sectionsRaw, contains('/Subtype/Image'));
      final sectionsStream = _extractPdfStreamText(sectionsPdf);
      expect(sectionsStream, contains('Total'));
      expect(sectionsStream, contains('(25)'));
      expect(sectionsStream, contains('(350.50)'));
      expect(sectionsStream, contains('(200.00)'));

      // 2. Driver Shift PDF embeds logo
      final shiftPdf = await DataExportService.buildDriverShiftPdfBytes(
        driverName: 'Driver One',
        shiftTitle: 'Morning Shift',
        shiftDate: DateTime(2026, 12, 13),
        orders: [
          DriverShiftOrderExportData(
            orderNumber: 'ORD-1',
            deliveryFee: 30,
            driverManagerCommission: 3,
            platformProfit: 5,
            driverEarnings: 22,
          ),
        ],
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
        logoBytes: logoBytes,
      );
      expect(String.fromCharCodes(shiftPdf), contains('/Subtype/Image'));

      // 3. Driver Settlement PDF embeds logo AND totals Subtotal column
      final settlementPdf =
          await DataExportService.buildDriverSettlementPdfBytes(
        driverName: 'Driver Two',
        periodStart: DateTime(2026, 12, 1),
        periodEnd: DateTime(2026, 12, 13),
        totalCollectedCash: 350,
        totalReimbursed: 100,
        totalDeliveryFees: 60,
        netBalance: -190,
        orders: [
          DriverSettlementOrderExportData(
            orderNumber: 'ORD-10',
            settledAt: DateTime(2026, 12, 5),
            subtotal: 150,
            reimbursedAmount: 40,
            collectedCash: 180,
            deliveryFee: 30,
            netAmount: -110,
          ),
          DriverSettlementOrderExportData(
            orderNumber: 'ORD-11',
            settledAt: DateTime(2026, 12, 6),
            subtotal: 170,
            reimbursedAmount: 60,
            collectedCash: 170,
            deliveryFee: 30,
            netAmount: -80,
          ),
        ],
        isRtl: false,
        baseFont: pw.Font.helvetica(),
        boldFontOverride: pw.Font.helveticaBold(),
        logoBytes: logoBytes,
      );
      expect(String.fromCharCodes(settlementPdf), contains('/Subtype/Image'));
      final settlementStream = _extractPdfStreamText(settlementPdf);
      // 150 + 170 = 320.0 EGP subtotal total now rendered instead of '-'
      expect(settlementStream, contains('(320.0)'));
    });
  });
}
