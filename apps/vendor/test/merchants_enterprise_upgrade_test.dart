import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/vendors/presentation/vendor_provider.dart';
import 'package:vendor/features/vendors/presentation/vendors_screen.dart';
import 'package:vendor/features/vendors/presentation/vertical_provider.dart';
import 'package:vendor/features/vendors/presentation/widgets/add_product_dialog.dart';
import 'package:vendor/features/vendors/presentation/widgets/add_vendor_dialog.dart';
import 'package:vendor/features/wallet/presentation/widgets/manual_transaction_dialog.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeAdminVendorsRepository implements AdminVendorsRepository {
  @override
  Future<List<dynamic>> getMenuCategories(
    String vendorId, {
    String? branchId,
  }) async =>
      [
        {'id': 'cat-1', 'name': 'Main', 'nameAr': 'رئيسي'},
      ];

  @override
  Future<List<dynamic>> getBranches(String vendorId) async => [
        {'id': 'b-1', 'name': 'Main Branch', 'nameAr': 'الفرع الرئيسي'},
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVendorNotifier extends VendorNotifier {
  final VendorStateData initialData;
  final List<(String, String)> statusUpdates = [];

  _FakeVendorNotifier(this.initialData);

  @override
  AsyncValue<VendorStateData> build() => AsyncValue.data(initialData);

  @override
  Future<void> fetchVendors({String? vendorId, String? search}) async {}

  @override
  Future<void> updateVendorStatus(String id, String status) async {
    statusUpdates.add((id, status));
    final current = state.asData?.value ?? initialData;
    final updated = current.vendors.map((v) {
      if (v is Map && v['id']?.toString() == id) {
        return {...v, 'status': status};
      }
      return v;
    }).toList();
    state = AsyncValue.data(
      VendorStateData(vendors: updated, total: current.total),
    );
  }
}

class _FakeVerticalNotifier extends VerticalNotifier {
  List<dynamic> items;
  int fetchCalls = 0;

  _FakeVerticalNotifier(this.items);

  @override
  AsyncValue<List<dynamic>> build() => AsyncValue.data(items);

  @override
  Future<void> fetchVerticals() async {
    fetchCalls++;
  }

  @override
  Future<String?> createVertical(
    Map<String, dynamic> data, {
    List<int>? iconBytes,
    String? iconFileName,
  }) async {
    final created = {
      'id': 'vert-new-${items.length + 1}',
      'name': data['name'],
      'nameAr': data['nameAr'],
      'isActive': true,
      'sortOrder': items.length + 1,
      '_count': {'vendors': 0},
      'vendors': const [],
    };
    items = [...items, created];
    state = AsyncValue.data(items);
    return created['id'] as String;
  }
}

List<Map<String, dynamic>> _sampleVerticals() => [
      {
        'id': 'vert-rest',
        'name': 'Restaurants',
        'nameAr': 'مطاعم',
        'slug': 'restaurants',
        'isActive': true,
        'sortOrder': 1,
        '_count': {'vendors': 1},
        'vendors': const [],
      },
      {
        'id': 'vert-pharm',
        'name': 'Pharmacies',
        'nameAr': 'صيدليات',
        'slug': 'pharmacies',
        'isActive': true,
        'sortOrder': 2,
        '_count': {'vendors': 1},
        'vendors': const [],
      },
    ];

List<Map<String, dynamic>> _sampleVendors() => [
      {
        'id': 'v-1',
        'storeName': 'Koshary El Tahrir',
        'storeNameAr': 'كشري التحرير',
        'status': 'OPEN',
        'isContracted': true,
        'commissionRate': 15,
        'walletBalance': 4250,
        'phone': '+201012345678',
        'verticalId': 'vert-rest',
        'vertical': {
          'id': 'vert-rest',
          'name': 'Restaurants',
          'nameAr': 'مطاعم',
          'slug': 'restaurants',
        },
        'branches': [
          {'id': 'b-1', 'name': 'Nasr City'},
          {'id': 'b-2', 'name': 'Maadi'},
        ],
        '_count': {'orders': 48, 'orderFulfillments': 48},
      },
      {
        'id': 'v-2',
        'storeName': 'El Ezaby Pharmacy',
        'storeNameAr': 'صيدلية العزبي',
        'status': 'PAUSED',
        'isContracted': false,
        'commissionRate': 10,
        'walletBalance': -120,
        'phone': '01122334455',
        'verticalId': 'vert-pharm',
        'vertical': {
          'id': 'vert-pharm',
          'name': 'Pharmacies',
          'nameAr': 'صيدليات',
          'slug': 'pharmacies',
        },
        'branches': [
          {'id': 'b-3', 'name': 'Zamalek'},
        ],
        '_count': {'orders': 12, 'orderFulfillments': 12},
      },
    ];

Widget _wrapApp({
  required Widget child,
  required List<dynamic> overrides,
  Locale locale = const Locale('ar'),
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: theme ?? AppTheme.darkTheme,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Directionality(
        textDirection:
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_URL=https://api.otlob-egy.online');
  });

  group('ExternalActionLauncher.sanitizePhone', () {
    test('handles RTL-flipped plus, spaces, dashes, 00 prefix, and Egyptian numbers', () {
      expect(ExternalActionLauncher.sanitizePhone('01012345678+'), '+201012345678');
      expect(ExternalActionLauncher.sanitizePhone('201012345678+'), '+201012345678');
      expect(ExternalActionLauncher.sanitizePhone('+20 (101) 234-5678'), '+201012345678');
      expect(ExternalActionLauncher.sanitizePhone('00201012345678'), '+201012345678');
      expect(ExternalActionLauncher.sanitizePhone('01122334455'), '+201122334455');
      expect(ExternalActionLauncher.sanitizePhone(''), isEmpty);
      expect(ExternalActionLauncher.sanitizePhone('123'), isEmpty);
    });
  });

  group('VendorsScreen Enterprise UI', () {
    testWidgets(
      'renders segmented tabs, interactive 3-KPI cards, quick filter pills, and enterprise cards in Dark Mode Arabic RTL at 360px without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final vendorNotifier = _FakeVendorNotifier(
          VendorStateData(vendors: _sampleVendors(), total: 2),
        );
        final verticalNotifier = _FakeVerticalNotifier(_sampleVerticals());

        await tester.pumpWidget(
          _wrapApp(
            theme: AppTheme.darkTheme,
            locale: const Locale('ar'),
            overrides: [
              vendorProvider.overrideWith(() => vendorNotifier),
              verticalProvider.overrideWith(() => verticalNotifier),
            ],
            child: const SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: VendorsScreen(
                userRole: 'SUPER_ADMIN',
                permissions: ['MANAGE_VENDORS', 'MANAGE_FINANCE', 'VIEW_FINANCIALS'],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Segmented tabs present
        expect(find.byKey(const ValueKey('merchants_segmented_tabs')), findsOneWidget);

        // Both real vendors rendered with real contract pills & real metrics
        expect(find.text('كشري التحرير'), findsOneWidget);
        expect(find.text('صيدلية العزبي'), findsOneWidget);
        expect(find.text('شريك متعاقد • 15%'), findsOneWidget);
        expect(find.text('غير متعاقد • 10%'), findsOneWidget);
        expect(find.text('4,250 ج.م'), findsOneWidget);

        // Tap "نشط الآن" KPI card -> filters to active merchant only
        await tester.tap(find.byKey(const ValueKey('kpi_filter_open')));
        await tester.pumpAndSettle();
        expect(find.text('كشري التحرير'), findsOneWidget);
        expect(find.text('صيدلية العزبي'), findsNothing);

        // Reset Filters button restores both merchants
        await tester.tap(find.byKey(const ValueKey('reset_merchant_filters_btn')));
        await tester.pumpAndSettle();
        expect(find.text('كشري التحرير'), findsOneWidget);
        expect(find.text('صيدلية العزبي'), findsOneWidget);

        // Quick toggle status switch on v-1 calls updateVendorStatus('v-1', 'CLOSED')
        await tester.tap(find.byKey(const ValueKey('merchant_status_switch_v-1')));
        await tester.pumpAndSettle();
        expect(vendorNotifier.statusUpdates, [('v-1', 'CLOSED')]);

        // Delete is NOT exposed directly on card (only inside ⋮ More menu)
        expect(find.byIcon(LucideIcons.trash2), findsNothing);

        // Switch to Business Types tab inside Merchants
        await tester.tap(find.text('أنواع العمل').first);
        await tester.pumpAndSettle();
        expect(find.text('مطاعم'), findsWidgets);
        expect(find.text('صيدليات'), findsWidgets);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly in Light Mode English LTR at 360px without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('en'),
            overrides: [
              vendorProvider.overrideWith(
                () => _FakeVendorNotifier(
                  VendorStateData(vendors: _sampleVendors(), total: 2),
                ),
              ),
              verticalProvider.overrideWith(
                () => _FakeVerticalNotifier(_sampleVerticals()),
              ),
            ],
            child: const SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: VendorsScreen(
                userRole: 'SUPER_ADMIN',
                permissions: ['MANAGE_VENDORS', 'MANAGE_FINANCE', 'VIEW_FINANCIALS'],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Koshary El Tahrir'), findsOneWidget);
        expect(find.text('El Ezaby Pharmacy'), findsOneWidget);
        expect(find.text('Contracted • 15%'), findsOneWidget);

        // Scroll horizontal quick filters list to reveal Contracted Only pill
        final contractedPill = find.byKey(const ValueKey('quick_filter_contracted'));
        await tester.drag(find.byType(ListView).first, const Offset(-360, 0));
        await tester.pumpAndSettle();
        await tester.tap(contractedPill);
        await tester.pumpAndSettle();
        expect(find.text('Koshary El Tahrir'), findsOneWidget);
        expect(find.text('El Ezaby Pharmacy'), findsNothing);

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AddVendorDialog caching & inline Business Type creation', () {
    testWidgets(
      'reuses cached verticalProvider without re-fetching and creates/selects a new Business Type inline without losing typed fields',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final verticalNotifier = _FakeVerticalNotifier(_sampleVerticals());

        await tester.pumpWidget(
          _wrapApp(
            locale: const Locale('ar'),
            overrides: [
              verticalProvider.overrideWith(() => verticalNotifier),
            ],
            child: const AddVendorDialog(userRole: 'SUPER_ADMIN'),
          ),
        );
        await tester.pumpAndSettle();

        // Did NOT re-fetch verticals because cache was already populated
        expect(verticalNotifier.fetchCalls, 0);

        // Inline "+ نوع عمل جديد" button exists and opens compact creator
        final toggleBtn = find.byKey(const ValueKey('toggle_quick_add_bt'));
        expect(toggleBtn, findsOneWidget);
        await tester.ensureVisible(toggleBtn);
        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('quick_bt_name_en')),
          'Bakeries',
        );
        await tester.enterText(
          find.byKey(const ValueKey('quick_bt_name_ar')),
          'مخابز',
        );
        await tester.tap(find.byKey(const ValueKey('quick_bt_save_btn')));
        await tester.pumpAndSettle();

        // New Business Type was created and auto-selected in dropdown
        expect(verticalNotifier.items.length, 3);
        expect(find.textContaining('مخابز'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AddProductDialog currency & conditional Sell by Strip', () {
    testWidgets(
      'hides Sell by Strip for Restaurants and uses EGP/ج.م with zero dollarSign icons',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            locale: const Locale('ar'),
            overrides: [
              adminVendorsRepositoryProvider.overrideWithValue(
                _FakeAdminVendorsRepository(),
              ),
            ],
            child: const AddProductDialog(
              vendorId: 'v-1',
              vendorName: 'كشري التحرير',
              vendorType: 'restaurants',
              isAdmin: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(LucideIcons.dollarSign), findsNothing);
        expect(find.textContaining('ج.م'), findsWidgets);
        expect(find.textContaining('بالشريط'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows Sell by Strip for Pharmacies with zero dollarSign icons',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            locale: const Locale('ar'),
            overrides: [
              adminVendorsRepositoryProvider.overrideWithValue(
                _FakeAdminVendorsRepository(),
              ),
            ],
            child: const AddProductDialog(
              vendorId: 'v-2',
              vendorName: 'صيدلية العزبي',
              vendorType: 'pharmacies',
              isAdmin: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(LucideIcons.dollarSign), findsNothing);
        expect(find.textContaining('الشريط'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ManualTransactionDialog Live Balance Preview', () {
    testWidgets(
      'shows Live Balance Preview Box and warns when projected balance goes negative',
      (tester) async {
        tester.view.physicalSize = const Size(430, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            locale: const Locale('ar'),
            overrides: const [],
            child: const ManualTransactionDialog(
              entityId: 'v-1',
              isVendor: true,
              currentBalance: 100,
              entityName: 'كشري التحرير',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('wallet_live_preview_box')), findsOneWidget);

        // Default vendor type is PAYOUT (deduction). Entering 250 projects -150 -> negative warning!
        await tester.enterText(find.byType(TextField).first, '250');
        await tester.pumpAndSettle();

        expect(find.textContaining('-150.00'), findsOneWidget);
        expect(find.textContaining('سالب!'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
