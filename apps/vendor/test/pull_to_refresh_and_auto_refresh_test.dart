import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/orders/presentation/orders_provider.dart';
import 'package:vendor/features/users/presentation/user_provider.dart';
import 'package:vendor/features/vendors/presentation/vertical_provider.dart';
import 'package:vendor/features/vendors/presentation/verticals_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeAuthRepo extends Fake implements SharedAuthRepository {
  @override
  Future<bool> isLoggedIn() async => true;

  @override
  Future<String?> getUserRole() async => 'SUPER_ADMIN';

  @override
  Future<List<dynamic>> getVendorMemberships() async => const [];
}

class _FakeAdminOrdersRepo extends Fake implements AdminOrdersRepository {
  final List<String?> seenStatuses = [];

  @override
  Future<dynamic> ordersFindAll({
    String? vendorId,
    String? driverId,
    String? status,
    num? limit = 20,
    num? page = 1,
  }) async {
    seenStatuses.add(status);
    return {
      'orders': [
        {'id': 'ord-1', 'status': status ?? 'PENDING'},
      ],
      'total': 1,
    };
  }
}

class _FakeAdminUsersRepo extends Fake implements AdminUsersRepository {
  final List<Map<String, dynamic>> getUsersCalls = [];
  final List<Map<String, dynamic>> users = [
    {'id': 'u-1', 'name': 'Existing User', 'role': 'DRIVER'},
  ];

  @override
  Future<dynamic> getUsers({
    String? role,
    bool? isBanned,
    bool? includeDeleted,
    String? search,
    num? page = 1,
    num? limit = 20,
  }) async {
    getUsersCalls.add({
      'page': page,
      'limit': limit,
      'search': search,
      'role': role,
      'isBanned': isBanned,
    });
    return {
      'users': List<Map<String, dynamic>>.from(users),
      'total': users.length,
    };
  }

  @override
  Future<dynamic> addUser(RegisterDto dto) async {
    final created = {
      'id': 'u-2',
      'name': dto.name,
      'role': dto.role?.name ?? 'DRIVER',
    };
    users.insert(0, created);
    return created;
  }
}

class _TrackingVerticalNotifier extends VerticalNotifier {
  int fetchCount = 0;
  final List<dynamic> _items;
  _TrackingVerticalNotifier(this._items);

  @override
  AsyncValue<List<dynamic>> build() => AsyncValue.data(_items);

  @override
  Future<void> fetchVerticals() async {
    fetchCount++;
    state = AsyncValue.data(_items);
  }
}

void main() {
  test(
    'OrdersNotifier.fetchOrders preserves filters when params is null and clears them when params is empty',
    () async {
      final ordersRepo = _FakeAdminOrdersRepo();
      final container = ProviderContainer(
        overrides: [
          sharedAuthRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          adminOrdersRepositoryProvider.overrideWithValue(ordersRepo),
        ],
      );
      addTearDown(container.dispose);

      container.listen(ordersProvider, (_, _) {});

      await container
          .read(ordersProvider.notifier)
          .fetchOrders(params: {'status': 'PENDING'});
      expect(ordersRepo.seenStatuses.last, 'PENDING');

      // Omitting params (e.g., mutation auto-refresh) preserves active filter.
      await container.read(ordersProvider.notifier).fetchOrders();
      expect(ordersRepo.seenStatuses.last, 'PENDING');

      // Passing explicit empty params clears the status filter ("All").
      await container
          .read(ordersProvider.notifier)
          .fetchOrders(params: const {});
      expect(ordersRepo.seenStatuses.last, isNull);
    },
  );

  test(
    'UserNotifier preserves active filters on refreshCurrent and jumps to page 1 on addUser',
    () async {
      final usersRepo = _FakeAdminUsersRepo();
      final container = ProviderContainer(
        overrides: [
          adminUsersRepositoryProvider.overrideWithValue(usersRepo),
        ],
      );
      addTearDown(container.dispose);

      container.listen(userProvider, (_, _) {});

      await container.read(userProvider.notifier).fetchUsers(
            page: 3,
            search: 'ahmed',
            role: 'DRIVER',
            isBanned: false,
          );

      await container.read(userProvider.notifier).refreshCurrent();
      expect(usersRepo.getUsersCalls.last['page'], 3);
      expect(usersRepo.getUsersCalls.last['search'], 'ahmed');
      expect(usersRepo.getUsersCalls.last['role'], 'DRIVER');
      expect(usersRepo.getUsersCalls.last['isBanned'], false);

      await container.read(userProvider.notifier).addUser(
            name: 'New Driver',
            email: 'new@example.com',
            phone: '+201001234567',
            password: 'Secret123!',
            role: 'DRIVER',
          );

      // Should auto-refresh back to page 1 while preserving filters, and include new user.
      expect(usersRepo.getUsersCalls.last['page'], 1);
      expect(usersRepo.getUsersCalls.last['search'], 'ahmed');
      expect(usersRepo.getUsersCalls.last['role'], 'DRIVER');
      final users = container.read(userProvider).value!.users;
      expect(users.any((u) => u['name'] == 'New Driver'), isTrue);
    },
  );

  testWidgets(
    'VerticalsScreen supports pull-to-refresh when standalone',
    (tester) async {
      final notifier = _TrackingVerticalNotifier([
        {
          'id': 'v-1',
          'name': 'Restaurants',
          'nameAr': 'مطاعم',
          'isActive': true,
          '_count': {'vendors': 2},
        },
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            verticalProvider.overrideWith(() => notifier),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: VerticalsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialCount = notifier.fetchCount;
      await tester.fling(
        find.text('Restaurants'),
        const Offset(0, 350),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(notifier.fetchCount, greaterThan(initialCount));
    },
  );
}
