import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/wallet/presentation/platform_transactions_screen.dart';
import 'package:vendor/features/wallet/presentation/settlement_logs_screen.dart';
import 'package:vendor/features/wallet/presentation/wallet_dashboard_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeWalletRepo extends Fake implements AdminWalletRepository {
  @override
  Future<dynamic> walletGetPendingTopUps() async => [];

  @override
  Future<dynamic> walletGetAllPlatformWallets() async => [];

  @override
  Future<dynamic> walletGetSettlementLogs({
    String? category,
    String? status,
    String? search,
    String? from,
    String? to,
    int page = 1,
    int limit = 30,
  }) async =>
      {
        'items': [
          {
            'id': 'topup:tu-1',
            'category': 'TOPUP_REQUEST',
            'type': 'TOPUP_APPROVED',
            'status': 'APPROVED',
            'amount': 500,
            'entityId': 'drv-1',
            'entityType': 'DRIVER',
            'entityName': 'Ahmed Driver',
            'entityNameAr': 'أحمد السائق',
            'actorName': 'Super Admin',
            'platformWalletNumber': '01099999999',
            'notes': 'Verified transfer',
            'createdAt': '2026-12-13T10:00:00.000Z',
          },
        ],
        'total': 1,
        'page': 1,
        'limit': 30,
        'totalPages': 1,
        'summary': {
          'totalCount': 1,
          'totalOwedAmount': 500,
          'totalSettledAmount': 2450,
        },
        'debtOverview': {
          'totalOwedAmount': 500,
          'totalSettledAmount': 2450,
          'debtorCount': 2,
          'unsettledCount': 1,
          'partiallySettledCount': 1,
          'settledCount': 1,
          'accounts': [
            {
              'entityId': 'drv-2',
              'entityType': 'DRIVER',
              'entityName': 'Omar Driver',
              'entityNameAr': 'عمر السائق',
              'entityPhone': '01022222222',
              'walletBalance': -320,
              'owedAmount': 320,
              'totalPaid': 0,
              'settlementCount': 0,
              'paymentStatus': 'UNSETTLED',
            },
            {
              'entityId': 'v-2',
              'entityType': 'VENDOR',
              'entityName': 'Alfy Pharmacy',
              'entityNameAr': 'صيدلية الألفي',
              'entityPhone': '01055555555',
              'walletBalance': -180,
              'owedAmount': 180,
              'totalPaid': 100,
              'settlementCount': 1,
              'paymentStatus': 'PARTIALLY_SETTLED',
            },
            {
              'entityId': 'drv-1',
              'entityType': 'DRIVER',
              'entityName': 'Ahmed Driver',
              'entityNameAr': 'أحمد السائق',
              'entityPhone': '01011111111',
              'walletBalance': 100,
              'owedAmount': 0,
              'totalPaid': 750,
              'settlementCount': 1,
              'paymentStatus': 'SETTLED',
            },
          ],
        },
      };

  @override
  Future<dynamic> walletGetPlatformTransactions({
    String? source,
    String? type,
    String? search,
    String? from,
    String? to,
    int page = 1,
    int limit = 30,
  }) async =>
      {
        'items': [
          {
            'id': 'driver:dtx-1',
            'source': 'DRIVER',
            'type': 'DELIVERY_FEE',
            'amount': 16,
            'balanceAfter': -2,
            'entityName': 'Ahmed Driver',
            'entityNameAr': 'أحمد السائق',
            'orderNumber': 'ORD-100',
            'createdAt': '2026-12-08T04:40:00.000Z',
          },
          {
            'id': 'driver:dtx-2',
            'source': 'DRIVER',
            'type': 'PENALTY',
            'amount': -2,
            'balanceAfter': -18,
            'entityName': 'Ahmed Driver',
            'entityNameAr': 'أحمد السائق',
            'orderNumber': 'ORD-100',
            'createdAt': '2026-12-08T04:42:00.000Z',
          },
        ],
        'total': 2,
        'page': 1,
        'limit': 30,
        'totalPages': 1,
        'summary': {
          'totalCount': 2,
          'totalInflow': 16,
          'totalOutflow': 2,
          'netAmount': 14,
        },
      };
}

Widget _wrap(Widget child, {Locale locale = const Locale('ar')}) {
  return ProviderScope(
    overrides: [
      adminWalletRepositoryProvider.overrideWithValue(_FakeWalletRepo()),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'SettlementLogsScreen shows total owed, total settled, unpaid vs paid accounts, and switches to history',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(const SettlementLogsScreen()));
      await tester.pumpAndSettle();

      // KPIs
      expect(find.text('500.00 ج.م'), findsOneWidget);
      expect(find.text('2,450.00 ج.م'), findsOneWidget);

      // Accounts list: who owes vs who paid
      expect(find.text('عمر السائق'), findsOneWidget);
      expect(find.text('صيدلية الألفي'), findsOneWidget);
      expect(find.text('320.00 ج.م'), findsOneWidget);

      // Filter to Unpaid only
      await tester.tap(find.widgetWithText(ChoiceChip, 'لم يسدد'));
      await tester.pumpAndSettle();
      expect(find.text('عمر السائق'), findsOneWidget);
      expect(find.text('أحمد السائق'), findsNothing);

      // Switch to History view
      await tester.tap(find.textContaining('سجل التسويات'));
      await tester.pumpAndSettle();
      expect(find.text('شحن محفظة مقبول'), findsOneWidget);
      expect(find.text('Verified transfer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PlatformTransactionsScreen renders flow summary and recent platform transactions without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(const PlatformTransactionsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('المعاملات الأخيرة'), findsOneWidget);
      expect(find.text('أرباح التوصيل'), findsWidgets);
      expect(find.text('غرامة'), findsWidgets);
      expect(find.text('ORD-100'), findsWidgets);
      expect(find.text('+16.00'), findsOneWidget);
      expect(find.text('-2.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'WalletDashboardScreen shows Settlement Log tab only for SUPER_ADMIN while ADMIN sees Recent Transactions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrap(
          const WalletDashboardScreen(
            userRole: 'ADMIN',
            canManageFinance: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المعاملات الأخيرة'), findsOneWidget);
      expect(find.text('سجل التسويات'), findsNothing);

      await tester.pumpWidget(
        _wrap(
          const WalletDashboardScreen(
            userRole: 'SUPER_ADMIN',
            canManageFinance: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('المعاملات الأخيرة'), findsOneWidget);
      expect(find.text('سجل التسويات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
