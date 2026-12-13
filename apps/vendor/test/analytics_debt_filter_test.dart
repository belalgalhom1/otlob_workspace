import 'package:data/data.dart';
import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/analytics/presentation/pages/analytics_screen.dart';
import 'package:vendor/features/analytics/presentation/widgets/driver_rank_table.dart';
import 'package:vendor/features/analytics/presentation/widgets/vendor_rank_table.dart';
import 'package:vendor/features/analytics/providers/analytics_provider.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

Widget _wrapApp(Widget child, {Locale locale = const Locale('ar')}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
}

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_URL=https://api.otlob-egy.online');
  });

  final sampleDrivers = [
    AnalyticsDriver(
      id: 'd-zero',
      name: 'صاحب ملاكي',
      totalOrders: 1,
      walletBalance: 0,
      tier: 'BRONZE',
      status: 'OFFLINE',
    ),
    AnalyticsDriver(
      id: 'd-pos',
      name: 'سائق رصيد موجب',
      totalOrders: 10,
      walletBalance: 120.5,
      tier: 'GOLD',
      status: 'ONLINE',
    ),
    AnalyticsDriver(
      id: 'd-small-debt',
      name: 'test',
      totalOrders: 29,
      walletBalance: -18,
      tier: 'BRONZE',
      status: 'ONLINE',
    ),
    AnalyticsDriver(
      id: 'd-big-debt',
      name: 'سائق مديونية عالية',
      totalOrders: 5,
      walletBalance: -250.25,
      tier: 'SILVER',
      status: 'OFFLINE',
    ),
  ];

  testWidgets(
    'DriverRankTable with sortBy=debt shows only negative balances sorted highest debt first with total banner',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topDriversProvider.overrideWith((ref) async => sampleDrivers),
          ],
          child: _wrapApp(const DriverRankTable(sortBy: 'debt')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('سائق مديونية عالية'), findsOneWidget);
      expect(find.text('test'), findsOneWidget);
      expect(find.text('صاحب ملاكي'), findsNothing);
      expect(find.text('سائق رصيد موجب'), findsNothing);
      expect(find.text('إجمالي المديونية'), findsOneWidget);
      expect(find.textContaining('-268.25'), findsOneWidget);

      final bigDebtY = tester.getTopLeft(find.text('سائق مديونية عالية')).dy;
      final smallDebtY = tester.getTopLeft(find.text('test')).dy;
      expect(bigDebtY, lessThan(smallDebtY));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DriverRankTable with sortBy=debt renders Arabic no-debt empty state when all drivers are >= 0',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topDriversProvider.overrideWith(
              (ref) async => [sampleDrivers[0], sampleDrivers[1]],
            ),
          ],
          child: _wrapApp(const DriverRankTable(sortBy: 'debt')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا يوجد سائقون عليهم مديونية حالياً'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AnalyticsScreen displays المديونية chip and tapping it filters drivers to debt only',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topDriversProvider.overrideWith((ref) async => sampleDrivers),
            topCustomersProvider.overrideWith((ref) async => const []),
            topVendorsProvider.overrideWith((ref) async => const []),
            topProductsProvider.overrideWith((ref) async => const []),
          ],
          child: _wrapApp(const AnalyticsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Initially all drivers are shown (sorted by orders)
      expect(find.text('صاحب ملاكي'), findsOneWidget);
      expect(find.text('المديونية'), findsOneWidget);

      await tester.tap(find.text('المديونية'));
      await tester.pumpAndSettle();

      expect(find.text('سائق مديونية عالية'), findsOneWidget);
      expect(find.text('test'), findsOneWidget);
      expect(find.text('صاحب ملاكي'), findsNothing);
      expect(find.text('سائق رصيد موجب'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'VendorRankTable with sortBy=debt filters negative vendor balances and sorts highest debt first',
    (tester) async {
      final vendors = [
        AnalyticsVendor(
          id: 'v-pos',
          storeName: 'Good Store',
          storeNameAr: 'متجر موجب',
          walletBalance: 300,
          totalOrders: 15,
          totalRevenue: 1500,
          totalCommission: 150,
        ),
        AnalyticsVendor(
          id: 'v-debt-1',
          storeName: 'Debt Store 1',
          storeNameAr: 'متجر مديونية 1',
          walletBalance: -45,
          totalOrders: 4,
          totalRevenue: 450,
          totalCommission: 45,
        ),
        AnalyticsVendor(
          id: 'v-debt-2',
          storeName: 'Debt Store 2',
          storeNameAr: 'متجر مديونية 2',
          walletBalance: -310,
          totalOrders: 9,
          totalRevenue: 3100,
          totalCommission: 310,
        ),
      ];

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topVendorsProvider.overrideWith((ref) async => vendors),
          ],
          child: _wrapApp(const VendorRankTable(sortBy: 'debt')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('متجر مديونية 2'), findsOneWidget);
      expect(find.text('متجر مديونية 1'), findsOneWidget);
      expect(find.text('متجر موجب'), findsNothing);
      expect(find.textContaining('-355.00'), findsOneWidget);

      final bigY = tester.getTopLeft(find.text('متجر مديونية 2')).dy;
      final smallY = tester.getTopLeft(find.text('متجر مديونية 1')).dy;
      expect(bigY, lessThan(smallY));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'buildDriversExportSection and buildVendorsExportSection filter and sort debt correctly',
    () {
      final driverSection = AnalyticsScreen.buildDriversExportSection(
        sampleDrivers,
        query: '',
        sortBy: 'debt',
        ar: true,
      );
      expect(driverSection.title, 'مديونيات السائقين');
      expect(driverSection.rows.length, 2);
      expect(driverSection.rows[0][1], 'سائق مديونية عالية');
      expect(driverSection.rows[0][6], '-250.25');
      expect(driverSection.rows[1][1], 'test');
      expect(driverSection.rows[1][6], '-18.00');

      final vendorSection = AnalyticsScreen.buildVendorsExportSection(
        [
          AnalyticsVendor(
            id: 'v-1',
            storeName: 'Zero',
            walletBalance: 0,
            totalOrders: 2,
            totalRevenue: 100,
            totalCommission: 10,
          ),
          AnalyticsVendor(
            id: 'v-2',
            storeName: 'Owed',
            walletBalance: -75.5,
            totalOrders: 3,
            totalRevenue: 755,
            totalCommission: 75.5,
          ),
        ],
        query: '',
        sortBy: 'debt',
        ar: false,
      );
      expect(vendorSection.title, 'Vendors Debt');
      expect(vendorSection.rows.length, 1);
      expect(vendorSection.rows.first[1], 'Owed');
      expect(vendorSection.rows.first[5], '-75.50');
    },
  );
}
