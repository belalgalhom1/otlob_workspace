import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:data/data.dart';
import 'package:api/api.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/users/presentation/user_provider.dart';
import 'package:core/core.dart';

part 'vendor_members_provider.g.dart';

@riverpod
class VendorMembersNotifier extends _$VendorMembersNotifier {
  @override
  AsyncValue<List<dynamic>> build(String vendorId) {
    Future.microtask(fetchMembers);
    return const AsyncValue.loading();
  }

  Future<void> _syncLinkedProviders() async {
    ref.invalidate(vendorMembershipsProvider);
    if (ref.read(userProvider).hasValue) {
      await ref.read(userProvider.notifier).refreshCurrent();
    }
  }

  Future<void> fetchMembers() async {
    if (!ref.mounted) return;
    final isInitialLoad = !state.hasValue;
    if (isInitialLoad) {
      state = const AsyncValue.loading();
    }
    try {
      final repository = ref.read(vendorMembersRepositoryProvider);
      final result = await repository.getMembers(vendorId);
      if (!ref.mounted) return;
      state = AsyncValue.data(result is List ? result : []);
    } catch (e, st) {
      if (!ref.mounted) return;
      if (isInitialLoad) {
        state = AsyncValue.error(ApiErrorMapper.fromError(e), st);
      }
    }
  }

  Future<void> addMember({
    required String email,
    required String phone,
    required String role,
    String? branchId,
    String? title,
    String? titleAr,
  }) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final trimmedPhone = phone.trim();
      final normalizedPhone = PhoneUtils.normalize(trimmedPhone);
      final trimmedTitle = title?.trim() ?? '';
      final trimmedTitleAr = titleAr?.trim() ?? '';

      final repository = ref.read(vendorMembersRepositoryProvider);
      await repository.addMember(
        vendorId,
        AddVendorMemberDto((b) {
          b.role = AddVendorMemberDtoRoleEnum.valueOf(role.toUpperCase());
          b.email = normalizedEmail;
          b.phone = normalizedPhone;
          if (branchId != null && branchId.isNotEmpty) {
            b.branchId = branchId;
          }
          if (trimmedTitle.isNotEmpty) {
            b.title = trimmedTitle;
          }
          if (trimmedTitleAr.isNotEmpty) {
            b.titleAr = trimmedTitleAr;
          }
        }),
      );
      await Future.wait([
        fetchMembers(),
        _syncLinkedProviders(),
      ]);
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> updateRole(
    String memberId,
    String role, {
    String? branchId,
    bool updateBranch = false,
    String? title,
    String? titleAr,
    bool updateTitle = false,
  }) async {
    try {
      if (updateBranch || updateTitle) {
        final dio = ref.read(dioProvider);
        final trimmedTitle = title?.trim() ?? '';
        final trimmedTitleAr = titleAr?.trim() ?? '';
        await dio.patch(
          '/vendors/$vendorId/members/$memberId/role',
          data: <String, dynamic>{
            'role': role.toUpperCase(),
            if (updateBranch)
              'branchId': (branchId != null && branchId.isNotEmpty)
                  ? branchId
                  : null,
            if (updateTitle)
              'title': trimmedTitle.isNotEmpty ? trimmedTitle : null,
            if (updateTitle)
              'titleAr': trimmedTitleAr.isNotEmpty ? trimmedTitleAr : null,
          },
        );
      } else {
        final repository = ref.read(vendorMembersRepositoryProvider);
        await repository.updateRole(
          vendorId,
          memberId,
          UpdateVendorMemberRoleDto((b) {
            b.role = UpdateVendorMemberRoleDtoRoleEnum.valueOf(
              role.toUpperCase(),
            );
            if (branchId != null && branchId.isNotEmpty) {
              b.branchId = branchId;
            }
          }),
        );
      }

      await Future.wait([
        fetchMembers(),
        _syncLinkedProviders(),
      ]);
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> removeMember(String memberId) async {
    try {
      final repository = ref.read(vendorMembersRepositoryProvider);
      await repository.removeMember(vendorId, memberId);
      await Future.wait([
        fetchMembers(),
        _syncLinkedProviders(),
      ]);
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }
}
