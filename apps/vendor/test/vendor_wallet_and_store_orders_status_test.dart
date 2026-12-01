import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/vendors/presentation/vendor_orders_screen.dart';
import 'package:vendor/features/wallet/presentation/vendor_wallet_provider.dart';
import 'package:vendor/features/wallet/presentation/admin_vendor_wallet_screen.dart';
import 'package:vendor/features/wallet/presentation/vendor_wallet_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeVendorWalletData extends VendorWalletData {
  @override
  Future<Map<String, dynamic>> build() async => {
        'balance': {'walletBalance': 1250.5},
        'transactions': <dynamic>[],
        'branches': <dynamic>[],
        'hasMore': false,
      };
}

class _FakeVendorOrdersRepo extends Fake implements VendorOrdersRepository {
  final List<String?> requestedStatuses = [];

  @override
  Future<dynamic> ordersFindAll({
    required String vendorId,
    String? status,
    num limit = 20,
    num page = 1,
  }) async {
    requestedStatuses.add(status);
    return {
      'orders': [
        {
          'id': 'ord-1',
          'orderNumber': '1001',
          'status': 'ACCEPTED',
          'total': 180,
          'customer': {'name': 'Omar'},
        },
        {
          'id': 'ord-2',
          'orderNumber': '1002',
          'status': 'READY_FOR_PICKUP',
          'total': 95,
          'customer': {'name': 'Sara'},
        },
        {
          'id': 'ord-3',
          'orderNumber': '1003',
          'status': 'DELIVERED',
          'total': 220,
          'customer': {'name': 'Ali'},
          'vendorFulfillments': [
            {'vendorId': vendorId, 'status': 'REJECTED'},
            {'vendorId': 'other-vendor', 'status': 'DELIVERED'},
          ],
        },
      ],
      'total': 3,
      'totalPages': 1,
    };
  }
}

void main() {
  testWidgets(
    'AdminVendorWalletScreen shows Current Balance without withdrawal wording (AR & EN)',
    (tester) async {
      const args = (
        vendorId: 'v-1',
        type: null,
        from: null,
        to: null,
        page: 1,
      );

      for (final locale in const [Locale('ar'), Locale('en')]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              adminVendorWalletProvider(args).overrideWith(
                (ref) async => {
                  'balance': {'walletBalance': 500},
                  'summary': <String, dynamic>{},
                  'transactions': <dynamic>[],
                  'page': 1,
                  'totalPages': 1,
                },
              ),
            ],
            child: MaterialApp(
              key: ValueKey('admin-wallet-${locale.languageCode}'),
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const AdminVendorWalletScreen(
                vendorId: 'v-1',
                vendorName: 'Demo Store',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (locale.languageCode == 'ar') {
          expect(find.text('الرصيد الحالي'), findsOneWidget);
          expect(find.text('الرصيد المتاح للسحب'), findsNothing);
        } else {
          expect(find.text('Current Balance'), findsOneWidget);
          expect(find.text('Available for withdrawal'), findsNothing);
        }
      }
    },
  );

  testWidgets(
    'VendorWalletScreen shows Current Balance and omits Available for withdrawal subtitle (AR & EN)',
    (tester) async {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              vendorWalletDataProvider.overrideWith(_FakeVendorWalletData.new),
            ],
            child: MaterialApp(
              key: ValueKey('vendor-wallet-${locale.languageCode}'),
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: VendorWalletScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (locale.languageCode == 'ar') {
          expect(find.text('الرصيد الحالي'), findsOneWidget);
          expect(find.text('رصيدك متاح للسحب'), findsNothing);
          expect(find.text('الرصيد المتاح'), findsNothing);
        } else {
          expect(find.text('Current Balance'), findsOneWidget);
          expect(find.text('Available for withdrawal'), findsNothing);
          expect(find.text('Available Balance'), findsNothing);
        }
      }
    },
  );

  testWidgets(
    'VendorOrdersScreen uses canonical backend OrderStatus filters and resolves vendor fulfillment status',
    (tester) async {
      final repo = _FakeVendorOrdersRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vendorOrdersRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: VendorOrdersScreen(
              vendorId: 'v-1',
              vendorName: 'Demo Store',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Non-existent CONFIRMED filter must not appear.
      expect(find.text('Confirmed'), findsNothing);

      // Canonical backend statuses appear on filter chips & order cards.
      expect(find.text('Accepted'), findsWidgets);
      expect(find.text('Ready for Pickup'), findsWidgets);
      // Multi-vendor order where this vendor rejected shows Rejected instead of Delivered.
      expect(find.text('Rejected'), findsOneWidget);

      // Tapping Accepted chip sends canonical ACCEPTED (not CONFIRMED) to backend.
      await tester.tap(find.text('Accepted').first);
      await tester.pumpAndSettle();
      expect(repo.requestedStatuses.last, 'ACCEPTED');

      // Tapping Ready for Pickup chip sends canonical READY_FOR_PICKUP (not READY).
      await tester.tap(find.text('Ready for Pickup').first);
      await tester.pumpAndSettle();
      expect(repo.requestedStatuses.last, 'READY_FOR_PICKUP');
    },
  );
}
