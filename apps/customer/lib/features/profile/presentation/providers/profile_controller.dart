import '../../../../core/services/media_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:data/providers.dart';
import 'package:api/api.dart';
import 'package:core/core.dart' hide TokenService, tokenServiceProvider;
import '../../../../core/providers/app_settings_provider.dart';
import '../../../../core/services/token_service.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import 'package:data/data.dart' show GoogleSignInService;
import 'package:flutter/foundation.dart';

part 'profile_controller.g.dart';

class ProfileState {
  final String name;
  final String email;
  final String phone;
  final String avatar;
  final bool isArabic;
  final bool hasPassword;
  final List<String> linkedProviders;
  final List<Map<String, dynamic>> addresses;

  const ProfileState({
    required this.name,
    required this.email,
    required this.phone,
    required this.avatar,
    required this.isArabic,
    this.hasPassword = true,
    this.linkedProviders = const [],
    this.addresses = const [],
  });

  ProfileState copyWith({
    String? name,
    String? email,
    String? phone,
    String? avatar,
    bool? isArabic,
    bool? hasPassword,
    List<String>? linkedProviders,
    List<Map<String, dynamic>>? addresses,
  }) {
    return ProfileState(
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatar: avatar ?? this.avatar,
      isArabic: isArabic ?? this.isArabic,
      hasPassword: hasPassword ?? this.hasPassword,
      linkedProviders: linkedProviders ?? this.linkedProviders,
      addresses: addresses ?? this.addresses,
    );
  }
}
@Riverpod(keepAlive: true)
class Profile extends _$Profile {
  @override
  ProfileState build() {
    final settings = ref.read(appSettingsProvider);
    ref.listen<AppSettingsState>(appSettingsProvider, (prev, next) {
      if (prev?.languageCode != next.languageCode) {
        state = state.copyWith(isArabic: next.languageCode == 'ar');
      }
    });
    
    ref.listen<AuthStatus>(authControllerProvider, (prev, next) {
      if (next == AuthStatus.authenticated && prev != AuthStatus.authenticated) {
        _init();
      } else if (next == AuthStatus.unauthenticated) {
        state = state.copyWith(
          name: '',
          email: '',
          phone: '',
          avatar: '',
          hasPassword: true,
          linkedProviders: const [],
          addresses: [],
        );
      }
    });
    
    // Initial placeholder state
    final initialState = ProfileState(
      name: '',
      email: '',
      phone: '',
      avatar: '',
      isArabic: settings.languageCode == 'ar',
      hasPassword: true,
      linkedProviders: const [],
      addresses: [],
    );
    
    // Asynchronously load real data if already authenticated
    if (ref.read(authControllerProvider) == AuthStatus.authenticated) {
      Future.microtask(() => _init());
    }
    
    return initialState;
  }

  Future<void> _init() async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    final addressRepo = ref.read(customerAddressesRepositoryProvider);
    final tokenService = ref.read(tokenServiceProvider);

    // 1. Try to load from local storage first for instant UI
    final localName = await tokenService.getUserName() ?? '';
    final localEmail = await tokenService.getUserEmail() ?? '';
    final localPhone = await tokenService.getUserPhone() ?? '';
    final localAvatar = await tokenService.getUserAvatar() ?? '';
    if (!ref.mounted || ref.read(authControllerProvider) != AuthStatus.authenticated) {
      return;
    }

    state = state.copyWith(
      name: localName,
      email: localEmail,
      phone: localPhone,
      avatar: localAvatar,
    );

    // 2. Fetch latest profile and saved addresses in parallel so home distances
    //    and delivery fees resolve immediately from the saved address without
    //    waiting sequentially on user metadata.
    await Future.wait([
      _refreshUserFromBackend(userRepo, tokenService),
      () async {
        try {
          final addresses = await addressRepo.getAddresses();
          if (!ref.mounted ||
              ref.read(authControllerProvider) != AuthStatus.authenticated) {
            return;
          }
          if (addresses is List) {
            state = state.copyWith(
              addresses: List<Map<String, dynamic>>.from(addresses),
            );
          }
        } catch (e) {
          debugPrint('Failed to fetch addresses: $e');
        }
      }(),
    ]);
  }

  Future<void> _refreshUserFromBackend(
    dynamic userRepo,
    TokenService tokenService,
  ) async {
    try {
      final raw = await userRepo.getUser();
      if (!ref.mounted || ref.read(authControllerProvider) != AuthStatus.authenticated) {
        return;
      }
      final Map<String, dynamic> data =
          raw is Map && raw['data'] is Map
              ? Map<String, dynamic>.from(raw['data'] as Map)
              : (raw is Map ? Map<String, dynamic>.from(raw) : const {});

      final name = data['name']?.toString() ?? '';
      final email = data['email']?.toString() ?? '';
      final phone = data['phone']?.toString() ?? '';
      final avatar = data['avatar']?.toString() ?? '';
      final hasPassword = data['hasPassword'] is bool
          ? data['hasPassword'] as bool
          : state.hasPassword;
      final linkedProviders = data['linkedProviders'] is Iterable
          ? (data['linkedProviders'] as Iterable)
              .map((p) => p.toString().trim().toUpperCase())
              .where((p) => p.isNotEmpty)
              .toList()
          : state.linkedProviders;

      // Sync to local storage
      await tokenService.saveUserName(name);
      await tokenService.saveUserEmail(email);
      await tokenService.saveUserPhone(phone);
      await tokenService.saveUserAvatar(avatar);
      if (!ref.mounted || ref.read(authControllerProvider) != AuthStatus.authenticated) {
        return;
      }

      state = state.copyWith(
        name: name,
        email: email,
        phone: phone,
        avatar: avatar,
        hasPassword: hasPassword,
        linkedProviders: linkedProviders,
      );
    } catch (e) {
      debugPrint('Failed to fetch profile: $e');
    }
  }

  Future<void> refreshProfile() async {
    if (ref.read(authControllerProvider) != AuthStatus.authenticated) return;
    await _refreshUserFromBackend(
      ref.read(sharedUserRepositoryProvider),
      ref.read(tokenServiceProvider),
    );
  }

  Future<void> linkSocialAccount(String provider) async {
    final normalized = provider.trim().toUpperCase();
    if (normalized != 'GOOGLE') {
      throw Exception('auth.error.unsupported_social_provider');
    }
    final idToken = await GoogleSignInService.getIdToken();
    final authRepo = ref.read(sharedAuthRepositoryProvider);
    final dto = SocialLoginDto(
      (b) => b
        ..provider = SocialLoginDtoProviderEnum.GOOGLE
        ..idToken = idToken
        ..app = SocialLoginDtoAppEnum.customer,
    );
    await authRepo.linkSocialAccount(dto);
    final updated = {...state.linkedProviders, normalized}.toList();
    state = state.copyWith(linkedProviders: updated);
    await refreshProfile();
  }

  Future<void> unlinkSocialAccount(String provider) async {
    final normalized = provider.trim().toUpperCase();
    final authRepo = ref.read(sharedAuthRepositoryProvider);
    await authRepo.unlinkSocialAccount(normalized);
    if (normalized == 'GOOGLE') {
      await GoogleSignInService.signOut();
    }
    final updated = state.linkedProviders
        .where((p) => p.toUpperCase() != normalized)
        .toList();
    state = state.copyWith(linkedProviders: updated);
    await refreshProfile();
  }

  Future<void> setPassword(String newPassword) async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    await userRepo.setPassword(newPassword);
    state = state.copyWith(hasPassword: true);
  }

  Future<void> updateProfileData({
    required String name,
    String? email,
    required String phone,
  }) async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    final tokenService = ref.read(tokenServiceProvider);

    try {
      final dto = UpdateUserDtoBuilder()
        ..name = name
        ..phone = phone;
      final trimmedEmail = email?.trim() ?? '';
      if (trimmedEmail.isNotEmpty &&
          trimmedEmail.toLowerCase() != state.email.trim().toLowerCase()) {
        dto.email = trimmedEmail;
      }

      await userRepo.updateUser(dto.build());

      await tokenService.saveUserName(name);
      await tokenService.saveUserPhone(phone);
      state = state.copyWith(name: name, phone: phone);
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<Map<String, dynamic>> requestEmailChange(
    String newEmail, {
    String? currentPassword,
  }) async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    try {
      final raw = await userRepo.requestEmailChange(
        newEmail.trim(),
        currentPassword: currentPassword,
      );
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return {'pendingEmail': newEmail.trim().toLowerCase()};
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<Map<String, dynamic>> verifyEmailChange({
    required String newEmail,
    required String code,
  }) async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    final tokenService = ref.read(tokenServiceProvider);
    try {
      final raw = await userRepo.verifyEmailChange(
        newEmail: newEmail.trim(),
        code: code.trim(),
      );
      final data = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};

      final verifiedEmail =
          data['email']?.toString().trim().isNotEmpty == true
              ? data['email'].toString().trim()
              : newEmail.trim().toLowerCase();

      final updatedProviders = data['linkedProviders'] is Iterable
          ? (data['linkedProviders'] as Iterable)
              .map((p) => p.toString().trim().toUpperCase())
              .where((p) => p.isNotEmpty)
              .toList()
          : state.linkedProviders;

      await tokenService.saveUserEmail(verifiedEmail);
      state = state.copyWith(
        email: verifiedEmail,
        linkedProviders: updatedProviders,
      );
      await refreshProfile();
      return data;
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  void toggleLanguage() {
    state = state.copyWith(isArabic: !state.isArabic);
  }

  Future<Map<String, dynamic>> addAddress(Map<String, dynamic> addressData) async {
    try {
      final addressRepo = ref.read(customerAddressesRepositoryProvider);
      
      final addressStr = addressData['address'] as String? ?? 'Unknown';
      final labelStr = addressData['label'] as String?;

      final detailsStr = [
        if (addressData['buildingName'] != null) 'Building: ${addressData['buildingName']}',
        if (addressData['apartmentNumber'] != null) 'Apt: ${addressData['apartmentNumber']}',
        if (addressData['floor'] != null) 'Floor: ${addressData['floor']}',
        if (addressData['additionalDirections'] != null) addressData['additionalDirections']
      ].join(', ');

      final builder = CreateAddressDtoBuilder()
        ..address = addressStr
        ..isDefault = addressData['isDefault'] ?? false;
        
      if (labelStr != null && labelStr.isNotEmpty) {
        builder.label = labelStr;
      }
        
      if (detailsStr.isNotEmpty) {
        builder.details = detailsStr;
      }
      
      if (addressData['location'] != null && addressData['location'] is List && addressData['location'].length >= 2) {
        builder.location.replace([
          (addressData['location'][0] as num).toDouble(),
          (addressData['location'][1] as num).toDouble(),
        ]);
      }
      
      final address = await addressRepo.createAddress(builder.build());
      final created = Map<String, dynamic>.from(address);
      final isNewDefault = created['isDefault'] == true;
      final existing = isNewDefault
          ? state.addresses
              .map((a) => {...a, 'isDefault': false})
              .toList()
          : state.addresses;

      // Prepend to match backend ORDER BY "createdAt" DESC so the newest
      // address becomes active immediately without requiring an app restart.
      state = state.copyWith(addresses: [created, ...existing]);
      // First address saved — release the post-login address gate.
      ref.read(needsAddressProvider.notifier).set(false);
      return created;
    } catch (e) {
      debugPrint('Add Address Error: $e');
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> editAddress(String id, Map<String, dynamic> addressData) async {
    try {
      final addressRepo = ref.read(customerAddressesRepositoryProvider);
      
      final addressStr = addressData['address'] as String? ?? '';
      final labelStr = addressData['label'] as String?;

      final detailsStr = [
        if (addressData['buildingName'] != null) 'Building: ${addressData['buildingName']}',
        if (addressData['apartmentNumber'] != null) 'Apt: ${addressData['apartmentNumber']}',
        if (addressData['floor'] != null) 'Floor: ${addressData['floor']}',
        if (addressData['additionalDirections'] != null) addressData['additionalDirections']
      ].join(', ');

      final builder = UpdateAddressDtoBuilder();
      
      if (addressStr.isNotEmpty) builder.address = addressStr;
      if (labelStr != null && labelStr.isNotEmpty) builder.label = labelStr;
      if (addressData['isDefault'] != null) builder.isDefault = addressData['isDefault'];
        
      if (detailsStr.isNotEmpty) builder.details = detailsStr;
      
      if (addressData['location'] != null && addressData['location'] is List && addressData['location'].length >= 2) {
        builder.location.replace([
          (addressData['location'][0] as num).toDouble(),
          (addressData['location'][1] as num).toDouble(),
        ]);
      }
      
      final updatedAddress = await addressRepo.updateAddress(id, builder.build());
      final updatedMap = Map<String, dynamic>.from(updatedAddress);
      final isNowDefault = updatedMap['isDefault'] == true;
      
      state = state.copyWith(
        addresses: state.addresses.map((a) {
          if (a['id'] == id) return updatedMap;
          return isNowDefault ? {...a, 'isDefault': false} : a;
        }).toList(),
      );
    } catch (e) {
      debugPrint('Edit Address Error: $e');
      rethrow;
    }
  }

  Future<void> removeAddress(String id) async {
    try {
      final addressRepo = ref.read(customerAddressesRepositoryProvider);
      await addressRepo.deleteAddress(id);

      state = state.copyWith(
        addresses: state.addresses.where((a) => a['id'] != id).toList(),
      );
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }

  Future<void> pickAndUploadAvatar() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image != null) {
      final media = ref.read(mediaServiceProvider);
      final cropped = await media.cropAvatar(sourcePath: image.path);
      if (cropped == null) return; // User cancelled cropping

      final userRepo = ref.read(sharedUserRepositoryProvider);
      final tokenService = ref.read(tokenServiceProvider);
      
      try {
        final multipartFile = await MultipartFile.fromFile(cropped.path);
        final data = await userRepo.uploadAvatar(multipartFile);
        
        final avatarUrl = data['avatar'];
        if (avatarUrl != null) {
          await tokenService.saveUserAvatar(avatarUrl);
          state = state.copyWith(avatar: avatarUrl);
        }
      } catch (e) {
        throw ApiErrorMapper.fromError(e);
      }
    }
  }

  Future<void> removeAvatar() async {
    final userRepo = ref.read(sharedUserRepositoryProvider);
    final tokenService = ref.read(tokenServiceProvider);
    try {
      await userRepo.deleteAvatar();
      await tokenService.saveUserAvatar('');
      state = state.copyWith(avatar: '');
    } catch (e) {
      throw ApiErrorMapper.fromError(e);
    }
  }
}

