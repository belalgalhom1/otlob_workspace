import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/driver_breaks/presentation/driver_breaks_providers.dart';
import 'package:vendor/features/vendors/presentation/vendor_members_provider.dart';
import 'package:data/data.dart';
import 'package:api/api.dart';
import 'package:core/core.dart';

part 'user_provider.g.dart';

class UsersStateData {
  final List<dynamic> users;
  final int total;
  final int page;
  final int limit;
  UsersStateData({
    this.users = const [],
    this.total = 0,
    this.page = 1,
    this.limit = 20,
  });
}

@Riverpod(keepAlive: true)
class UserNotifier extends _$UserNotifier {
  String? _lastSearch;
  String? _lastRole;
  bool? _lastIsBanned;

  @override
  AsyncValue<UsersStateData> build() {
    return const AsyncValue.loading();
  }

  Future<void> fetchUsers({
    int page = 1,
    int limit = 20,
    String? search,
    String? role,
    bool? isBanned,
  }) async {
    final isInitialLoad = !state.hasValue;
    if (isInitialLoad) {
      state = const AsyncValue.loading();
    }
    _lastSearch = search;
    _lastRole = role;
    _lastIsBanned = isBanned;
    try {
      final repository = ref.read(adminUsersRepositoryProvider);
      final result = await repository.getUsers(
        page: page,
        limit: limit,
        search: search,
        role: role,
        isBanned: isBanned,
      );
      state = AsyncValue.data(
        UsersStateData(
          users: result['users'] ?? result['items'] ?? [],
          total: result['total'] ?? 0,
          page: page,
          limit: limit,
        ),
      );
    } catch (e, st) {
      if (isInitialLoad) {
        state = AsyncValue.error(ApiErrorMapper.fromError(e), st);
      }
    }
  }

  Future<void> refreshCurrent({int? page}) {
    return fetchUsers(
      page: page ?? state.value?.page ?? 1,
      limit: state.value?.limit ?? 20,
      search: _lastSearch,
      role: _lastRole,
      isBanned: _lastIsBanned,
    );
  }

  void _invalidateLinkedProviders({
    String? role,
    String? vendorId,
    String? oldVendorId,
  }) {
    if (vendorId != null && vendorId.isNotEmpty) {
      ref.invalidate(vendorMembersProvider(vendorId));
      ref.invalidate(vendorMembershipsProvider);
    }
    if (oldVendorId != null &&
        oldVendorId.isNotEmpty &&
        oldVendorId != vendorId) {
      ref.invalidate(vendorMembersProvider(oldVendorId));
      ref.invalidate(vendorMembershipsProvider);
    }
    if (role == null || role.toUpperCase() == 'DRIVER') {
      ref.invalidate(driverBreakSearchProvider);
    }
  }

  Future<void> addUser({
    required String name,
    required String email,
    required String password,
    required String role,
    String? phone,
    String? vendorId,
    String? vendorRole,
    String? title,
    String? titleAr,
    List<String>? permissions,
  }) async {
    final normalizedRole = role.toUpperCase();
    final trimmedVendorId = vendorId?.trim();
    final hasVendorAssignment =
        normalizedRole == 'VENDOR_MEMBER' &&
        trimmedVendorId != null &&
        trimmedVendorId.isNotEmpty;
    final resolvedVendorRole =
        (vendorRole != null && vendorRole.trim().isNotEmpty)
            ? vendorRole.trim().toUpperCase()
            : 'STAFF';

    final repository = ref.read(adminUsersRepositoryProvider);
    final result = await repository.addUser(RegisterDto((b) {
      b.name = name;
      b.email = email;
      b.password = password;
      b.role = RegisterDtoRoleEnum.valueOf(normalizedRole);
      if (phone != null) b.phone = phone;
      if (hasVendorAssignment) {
        b.vendorId = trimmedVendorId;
        b.vendorRole = RegisterDtoVendorRoleEnum.valueOf(resolvedVendorRole);
      }
    }));
    if (result == null) throw Exception('user.error.add_failed');

    final userIdStr = (result is Map
            ? (result['id'] ??
                (result['user'] is Map ? result['user']['id'] : null))
            : null)
        ?.toString();
    try {
      if (userIdStr != null &&
          userIdStr.isNotEmpty &&
          (title != null || titleAr != null || permissions != null)) {
        await repository.updateUser(
          userIdStr,
          AdminUpdateUserDto((b) {
            if (title != null) b.title = title;
            if (titleAr != null) b.titleAr = titleAr;
            if (permissions != null) {
              b.permissions.replace(
                permissions
                    .map((e) => AdminUpdateUserDtoPermissionsEnum.valueOf(e)),
              );
            }
          }),
        );
      }
    } finally {
      _invalidateLinkedProviders(
        role: normalizedRole,
        vendorId: trimmedVendorId,
      );
      await refreshCurrent(page: 1);
    }
  }

  Future<void> updateUser({
    required String id,
    String? name,
    String? email,
    String? phone,
    String? role,
    String? vendorId,
    String? oldVendorId,
    String? oldMemberId,
    String? vendorRole,
    String? password,
    String? title,
    String? titleAr,
    List<String>? permissions,
  }) async {
    final repository = ref.read(adminUsersRepositoryProvider);
    final result = await repository.updateUser(
      id,
      AdminUpdateUserDto((b) {
        if (name != null) b.name = name;
        if (email != null) b.email = email;
        if (phone != null) b.phone = phone;
        if (role != null) b.role = AdminUpdateUserDtoRoleEnum.valueOf(role.toUpperCase());
        if (vendorId != null) b.vendorId = vendorId;
        if (vendorRole != null) b.vendorRole = AdminUpdateUserDtoVendorRoleEnum.valueOf(vendorRole.toUpperCase());
        if (password != null) b.password = password;
        if (title != null) b.title = title;
        if (titleAr != null) b.titleAr = titleAr;
        if (permissions != null) b.permissions.replace(permissions.map((e) => AdminUpdateUserDtoPermissionsEnum.valueOf(e)));
      })
    );
    if (result == null) throw Exception('user.error.update_failed');

    _invalidateLinkedProviders(
      role: role,
      vendorId: vendorId,
      oldVendorId: oldVendorId,
    );
    await refreshCurrent();
  }

  Future<void> deleteUser(String id) async {
    final repository = ref.read(adminUsersRepositoryProvider);
    final result = await repository.deleteUser(id);
    if (result == null) throw Exception('user.error.delete_failed');
    _invalidateLinkedProviders();
    await refreshCurrent();
  }

  Future<void> banUser(String id, {String? reason}) async {
    final repository = ref.read(adminUsersRepositoryProvider);
    await repository.banUser(id, reason ?? 'No reason provided');
    await refreshCurrent();
  }

  Future<void> unbanUser(String id) async {
    final repository = ref.read(adminUsersRepositoryProvider);
    await repository.unbanUser(id);
    await refreshCurrent();
  }
}

