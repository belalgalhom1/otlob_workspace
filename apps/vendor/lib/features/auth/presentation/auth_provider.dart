import 'dart:async';

import 'package:api/api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:vendor/core/providers.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:data/providers.dart' as data_providers;
import 'package:vendor/features/orders/presentation/orders_provider.dart';
import 'package:vendor/features/tickets/presentation/ticket_provider.dart';
import 'package:vendor/features/users/presentation/user_provider.dart';
import 'package:vendor/features/promotions/presentation/promotion_provider.dart';
import 'package:vendor/features/vendors/presentation/vendor_provider.dart';
import 'package:vendor/features/vendors/presentation/vertical_provider.dart';
import 'package:vendor/features/zones/presentation/zone_provider.dart';
import 'package:vendor/features/settings/presentation/bloc/settings_provider.dart';
import 'package:vendor/features/wallet/presentation/vendor_wallet_provider.dart';
import 'package:vendor/features/wallet/data/wallet_providers.dart';

part 'auth_provider.g.dart';

class UpdateStoreUrl extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final updateStoreUrlProvider =
    NotifierProvider<UpdateStoreUrl, String?>(UpdateStoreUrl.new);

class VendorPostAuthRoute extends Notifier<String> {
  @override
  String build() => '/dashboard';

  void set(String value) => state = value;
}

final vendorPostAuthRouteProvider =
    NotifierProvider<VendorPostAuthRoute, String>(VendorPostAuthRoute.new);

@Riverpod(keepAlive: true)
class AuthNotifier extends _$AuthNotifier {
  bool _logoutInProgress = false;

  @override
  AsyncValue<bool> build() {
    final sub = unauthenticatedEventStream.stream.listen((_) {
      _handleUnauthenticated();
    });

    ref.onDispose(() {
      sub.cancel();
    });

    return const AsyncValue.data(false);
  }

  Future<void> _handleUnauthenticated() async {
    if (_logoutInProgress) return;
    if (state.value == false) return;
    // The interceptor fires this once it has concluded the session is unusable
    // (refresh token missing, or refresh 401/403), and may have already cleared
    // the tokens. Always run logout: with no session left it skips the network
    // calls and simply flips state to false so the router bounces to login,
    // instead of stranding the dashboard on an error card.
    logout();
  }

  void _initPushInBackground(String role) {
    unawaited(
      Future<void>(() async {
        try {
          if (!ref.mounted) return;
          final pushService = ref.read(pushNotificationServiceProvider);
          await pushService.initialize();
          if (!ref.mounted) return;
          ref.invalidate(data_providers.sharedNotificationsProvider);
          ref.invalidate(data_providers.sharedInboxCountsProvider);
        } catch (_) {}
      }),
    );
  }

  Future<String> _resolvePostAuthRoute(
    String? role, {
    required bool checkMaintenance,
  }) async {
    final termsFuture = ref
        .read(sharedLegalDocumentsRepositoryProvider)
        .getAcceptanceStatus()
        .timeout(const Duration(seconds: 4))
        .catchError((_) => null);

    final maintenanceFuture = checkMaintenance
        ? checkAppStatus(
            ref.read(sharedPlatformSettingsRepositoryProvider),
            appType: AppVersionCheckDtoAppTypeEnum.vendor,
          )
            .timeout(const Duration(seconds: 4), onTimeout: () => null)
            .catchError((_) => null)
        : Future<AppStatusResult?>.value(null);

    final results = await Future.wait<dynamic>([
      termsFuture,
      maintenanceFuture,
    ]);

    final acceptanceStatus = results[0] as Map<String, dynamic>?;
    final appStatus = results[1] as AppStatusResult?;

    var route = '/dashboard';
    if (appStatus?.mustUpdate == true) {
      if (ref.mounted) {
        ref.read(updateStoreUrlProvider.notifier).set(appStatus!.storeUrl);
      }
      route = '/update-required';
    } else if (acceptanceStatus?['needsAcceptance'] == true) {
      route = '/terms-acceptance';
    } else if (checkMaintenance &&
        role == 'VENDOR_MEMBER' &&
        appStatus?.maintenance == true) {
      route = '/maintenance';
    } else if (role == 'VENDOR_MEMBER') {
      final vendorId = ref.read(activeVendorProvider);
      if (vendorId == null || vendorId.isEmpty) {
        route = '/select-vendor';
      }
    }

    if (ref.mounted) {
      ref.read(vendorPostAuthRouteProvider.notifier).set(route);
    }
    return route;
  }

  Future<void> login(String email, String password) async {
    state = const AsyncValue.loading();
    try {
      debugPrint('DEBUG: Calling repository.login...');
      final repository = ref.read(sharedAuthRepositoryProvider);
      final response = await repository.login(email, password, appType: 'vendor');
      if (response != null && response['access_token'] != null) {
        await _finishVendorLogin(repository);
      } else {
        debugPrint('DEBUG: Invalid credentials error');
        state = AsyncValue.error(
          'auth.error.invalid_credentials',
          StackTrace.current,
        );
      }
    } catch (e, st) {
      debugPrint('DEBUG: Exception in login: $e\n$st');
      if (e.toString() == 'ACCESS_DENIED') {
        state = AsyncValue.error('common.error.forbidden', st);
      } else {
        state = AsyncValue.error(ApiErrorMapper.fromError(e), st);
      }
    }
  }

  Future<void> requestVendorMemberActivation(String email) async {
    try {
      final repository = ref.read(sharedAuthRepositoryProvider);
      await repository.requestVendorMemberActivation(email);
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> completeVendorMemberActivation({
    required String email,
    required String code,
    required String name,
    required String password,
  }) async {
    try {
      final repository = ref.read(sharedAuthRepositoryProvider);
      final response = await repository.completeVendorMemberActivation(
        email: email,
        code: code,
        name: name,
        password: password,
      );
      if (response != null && response['access_token'] != null) {
        await _finishVendorLogin(repository);
      } else {
        throw 'auth.error.invalid_credentials';
      }
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> loginWithGoogle() async {
    state = const AsyncValue.loading();
    try {
      final idToken = await GoogleSignInService.getIdToken();
      final repository = ref.read(sharedAuthRepositoryProvider);
      final response = await repository.socialLogin(
        SocialLoginDto((b) => b
          ..provider = SocialLoginDtoProviderEnum.GOOGLE
          ..idToken = idToken
          ..app = SocialLoginDtoAppEnum.vendor),
      );
      if (response != null && response['access_token'] != null) {
        await _finishVendorLogin(repository);
      } else {
        state = AsyncValue.error(
          'auth.error.invalid_credentials',
          StackTrace.current,
        );
      }
    } catch (e, st) {
      if (e.toString().contains('google.sign_in.no_token')) {
        state = const AsyncValue.data(false);
        return;
      }
      debugPrint('DEBUG: Exception in loginWithGoogle: $e\n$st');
      state = AsyncValue.error(ApiErrorMapper.fromError(e), st);
    }
  }

  Future<void> _finishVendorLogin(SharedAuthRepository repository) async {
    final role = await repository.getUserRole();
    if (role != 'ADMIN' && role != 'SUPER_ADMIN' && role != 'VENDOR_MEMBER' && role != 'DRIVER_MANAGER') {
      await logout();
      state = AsyncValue.error(
        'auth.error.unauthorized_role',
        StackTrace.current,
      );
      return;
    }

    _clearVendorState();

    // Seed the active vendor for single-membership accounts so they land
    // on the dashboard instead of the vendor-selection screen.
    await _seedActiveVendor(repository, onlySingle: true);
    await _resolvePostAuthRoute(role, checkMaintenance: true);

    _initPushInBackground(role ?? 'VENDOR');

    debugPrint('DEBUG: Setting state to data(true)');
    state = const AsyncValue.data(true);
  }

  Future<void> _seedActiveVendor(
    SharedAuthRepository repository, {
    bool onlySingle = false,
  }) async {
    try {
      final memberships = await repository.getVendorMemberships();
      if (memberships.isEmpty) return;
      if (onlySingle && memberships.length != 1) return;
      final map = memberships.first as Map<String, dynamic>;
      final vendorId = map['vendorId'] as String?;
      if (vendorId != null && vendorId.isNotEmpty) {
        await ref.read(activeVendorProvider.notifier).setActiveVendor(vendorId);
      }
    } catch (_) {}
  }

  Future<void> checkAuth() async {
    state = const AsyncValue.loading();
    try {
      final repository = ref.read(sharedAuthRepositoryProvider);
      final loggedIn = await repository.isLoggedIn();
      if (!loggedIn) {
        await ref.read(activeVendorProvider.notifier).clearActiveVendor();
        state = const AsyncValue.data(false);
        return;
      }

      final role = await repository.getUserRole();
      if (role != 'ADMIN' && role != 'SUPER_ADMIN' && role != 'VENDOR_MEMBER' && role != 'DRIVER_MANAGER') {
        await logout();
        state = const AsyncValue.data(false);
        return;
      }

      // Restore the previously selected vendor from persisted memberships so
      // splash does not bounce single-membership users to /select-vendor.
      // Multi-membership users keep choosing on the selection screen.
      await _seedActiveVendor(repository, onlySingle: true);

      final isExpired = await repository.isTokenExpired();
      if (isExpired) {
        try {
          await repository.refreshToken();
        } catch (e) {
          await logout();
          state = const AsyncValue.data(false);
          return;
        }
      }

      await _resolvePostAuthRoute(role, checkMaintenance: false);
      _initPushInBackground(role ?? 'VENDOR');
      state = const AsyncValue.data(true);
    } catch (e) {
      debugPrint('checkAuth error: $e');
      state = const AsyncValue.data(false);
    }
  }

  void _clearVendorState() {
    ref.invalidate(ordersProvider);
    ref.invalidate(ordersRefreshErrorProvider);
    ref.invalidate(activeVendorProvider);
    ref.invalidate(data_providers.sharedInboxProvider);
    ref.invalidate(data_providers.sharedChatProvider);
    ref.invalidate(data_providers.sharedInboxCountsProvider);
    ref.invalidate(ticketProvider);
    ref.invalidate(userProvider);
    ref.invalidate(promotionProvider);
    ref.invalidate(vendorProvider);
    ref.invalidate(verticalProvider);
    ref.invalidate(zoneProvider);
    ref.invalidate(settingsProvider);
    ref.invalidate(data_providers.sharedNotificationsProvider);
    ref.invalidate(data_providers.sharedNotificationSettingsProvider);
    ref.invalidate(vendorWalletDataProvider);
    ref.invalidate(pendingTopUpsProvider);
    ref.invalidate(platformWalletsProvider);
    ref.invalidate(notificationRouterProvider);
  }

  Future<void> logout() async {
    if (_logoutInProgress) return;
    _logoutInProgress = true;
    try {
      try {
        await GoogleSignInService.signOut().timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        await ref.read(activeVendorProvider.notifier).clearActiveVendor();
      } catch (_) {}
      try {
        ref.read(coreSocketServiceProvider).disconnect();
      } catch (_) {}

      final repository = ref.read(sharedAuthRepositoryProvider);

      if (await repository.isLoggedIn()) {
        String? fcmToken;
        try {
          final push = ref.read(pushNotificationServiceProvider);
          try {
            fcmToken = push.registeredToken;
          } catch (_) {}
          if (fcmToken == null || fcmToken.isEmpty) {
            try {
              fcmToken = await push
                  .getToken(waitForApns: false)
                  .timeout(const Duration(milliseconds: 500), onTimeout: () => null);
            } catch (_) {}
          }

          push.clearSessionState();
        } catch (_) {}

        try {
          // `/auth/logout` revokes the session and deletes the supplied
          // `fcmToken` atomically, avoiding a racing unawaited DELETE /devices
          // 401 after tokens are cleared.
          await repository.logout(
            fcmToken: fcmToken,
            timeout: const Duration(seconds: 3),
          );
        } catch (_) {}
      } else {
        try {
          ref.read(pushNotificationServiceProvider).clearSessionState();
        } catch (_) {}
      }

      ref.read(vendorPostAuthRouteProvider.notifier).set('/dashboard');
      state = const AsyncValue.data(false);
      _clearVendorState();
    } finally {
      _logoutInProgress = false;
    }
  }
}
