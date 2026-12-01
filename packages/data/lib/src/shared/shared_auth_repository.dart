import 'dart:async';

import 'package:api/api.dart';
import 'package:core/core.dart';
import '../shared/response_parser.dart';

/// Fallback error key used only when the server returned a 2xx response that
/// is missing the expected auth payload. Real auth failures (401/403/etc.)
/// surface as [DioException] from the generated API client and propagate
/// untouched so the backend's own error key reaches the UI.
const _missingAuthPayloadKey = 'auth.error.invalid_credentials';

class SharedAuthRepository {
  final AuthenticationApi _api;
  final TokenService _tokenService;
  final Dio? _dio;

  SharedAuthRepository(this._api, this._tokenService, {Dio? dio}) : _dio = dio;

  Future<dynamic> register(RegisterDto registerDto) async {
    final response = await _api.authControllerRegister(
      registerDto: registerDto
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> refreshTokens() async {
    final response = await _api.authControllerRefreshTokens();
    return ResponseParser.parse(response);
  }

  Future<dynamic> logoutAll() async {
    try {
      final response = await _api.authControllerLogoutAll();
      await _tokenService.clearSession();
      return ResponseParser.parse(response);
    } catch (_) {
      await _tokenService.clearSession();
      rethrow;
    }
  }

  Future<dynamic> forgotPassword(String contact) async {
    final response = await _api.authControllerForgotPassword(
      forgotPasswordDto: ForgotPasswordDto((b) => b..contact = contact)
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> resetPassword(String contact, String code, String newPassword) async {
    final response = await _api.authControllerResetPassword(
      resetPasswordDto: ResetPasswordDto((b) => b
        ..contact = contact
        ..code = code
        ..newPassword = newPassword
      )
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> sendVerification(String contact, String method) async {
    final response = await _api.authControllerSendVerification(
      sendOtpDto: SendOtpDto((b) => b
        ..contact = contact
        ..method = SendOtpDtoMethodEnum.valueOf(method.toUpperCase())
      )
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> confirmVerification(String contact, String code, {String? purpose}) async {
    final response = await _api.authControllerConfirmVerification(
      verifyOtpDto: VerifyOtpDto((b) => b
        ..contact = contact
        ..code = code
        ..purpose = purpose != null ? VerifyOtpDtoPurposeEnum.valueOf(purpose.toUpperCase()) : null
      )
    );
    return ResponseParser.parse(response);
  }

  Future<Map<String, dynamic>> _persistAuthResponse(dynamic response) async {
    final rawData = response.data;
    if (rawData == null) {
      throw Exception(_missingAuthPayloadKey);
    }

    Map<String, dynamic> payload = {};
    if (rawData is Map) {
      if (rawData['data'] is Map) {
        payload = Map<String, dynamic>.from(rawData['data'] as Map);
      } else {
        payload = Map<String, dynamic>.from(rawData);
      }
    } else if (rawData.data != null && rawData.data!.value is Map) {
      payload = Map<String, dynamic>.from(rawData.data!.value as Map);
    } else {
      final parsed = ResponseParser.parse(response);
      if (parsed is Map && parsed['data'] is Map) {
        payload = Map<String, dynamic>.from(parsed['data'] as Map);
      } else if (parsed is Map) {
        payload = Map<String, dynamic>.from(parsed);
      }
    }

    final accessToken = payload['access_token'];
    final refreshToken = payload['refresh_token'];
    if (payload.isNotEmpty &&
        accessToken is String &&
        accessToken.trim().isNotEmpty &&
        refreshToken is String &&
        refreshToken.trim().isNotEmpty) {
      final user = payload['user'] is Map
          ? Map<String, dynamic>.from(payload['user'] as Map)
          : null;
      List<dynamic> vendorMemberships = [];
      List<dynamic> permissions = [];

      if (user != null && user['vendorMemberships'] is Iterable) {
        vendorMemberships = (user['vendorMemberships'] as Iterable).toList();
      }
      if (user != null && user['permissions'] is Iterable) {
        permissions = (user['permissions'] as Iterable).toList();
      }

      await _tokenService.saveSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: user?['id']?.toString(),
        role: user?['role']?.toString(),
        name: user?['name']?.toString(),
        email: user?['email']?.toString(),
        phone: user?['phone']?.toString(),
        avatar: user?['avatar']?.toString(),
        vendorMemberships: vendorMemberships,
        permissions: permissions,
      );

      payload['vendorMemberships'] = vendorMemberships;
      payload['permissions'] = permissions;
      return payload;
    }

    throw Exception(_missingAuthPayloadKey);
  }

  Future<dynamic> login(String email, String password, {String? appType}) async {
    final response = await _api.authControllerLogin(
      loginDto: LoginDto((b) {
        b.email = email;
        b.password = password;
        if (appType != null) {
          b.app = appType;
        }
      }),
    );
    return _persistAuthResponse(response);
  }

  Future<dynamic> requestVendorMemberActivation(String email) async {
    final dio = _dio;
    if (dio == null) {
      throw StateError('Dio client is required for vendor member activation');
    }
    final response = await dio.post<dynamic>(
      '/auth/vendor-member/activate/request',
      data: {'email': email.trim().toLowerCase()},
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> completeVendorMemberActivation({
    required String email,
    required String code,
    required String name,
    required String password,
  }) async {
    final dio = _dio;
    if (dio == null) {
      throw StateError('Dio client is required for vendor member activation');
    }
    final response = await dio.post<dynamic>(
      '/auth/vendor-member/activate/complete',
      data: {
        'email': email.trim().toLowerCase(),
        'code': code.trim(),
        'name': name.trim(),
        'password': password,
      },
    );
    return _persistAuthResponse(response);
  }

  Future<dynamic> socialLogin(SocialLoginDto socialLoginDto) async {
    final response = await _api.authControllerSocialLogin(
      socialLoginDto: socialLoginDto,
    );
    return _persistAuthResponse(response);
  }

  Future<dynamic> linkSocialAccount(SocialLoginDto socialLoginDto) async {
    final response = await _api.authControllerLinkSocialAccount(
      socialLoginDto: socialLoginDto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> unlinkSocialAccount(String provider) async {
    final response = await _api.authControllerUnlinkSocialAccount(
      provider: provider.toUpperCase(),
    );
    return ResponseParser.parse(response);
  }

  Future<void> clearLocalSession() => _tokenService.clearSession();

  Future<void> logout({
    String? fcmToken,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    // Skip the network call when there is no session to revoke. Calling it
    // without a bearer token just 401s, and in combination with the auth
    // interceptor's stream event can turn into a logout feedback loop.
    final hasToken = await _tokenService.hasSession();
    if (hasToken) {
      final cancelToken = CancelToken();
      final timer = Timer(timeout, () {
        if (!cancelToken.isCancelled) {
          cancelToken.cancel('Logout request timed out');
        }
      });
      try {
        await _api.authControllerLogout(
          logoutDto: LogoutDto((b) {
            if (fcmToken != null) b.fcmToken = fcmToken;
          }),
          cancelToken: cancelToken,
        );
      } catch (_) {
      } finally {
        timer.cancel();
      }
    }
    await _tokenService.clearSession();
  }

  Future<String?> getUserId() => _tokenService.getUserId();
  Future<String?> getUserRole() => _tokenService.getUserRole();
  Future<String?> getUserName() => _tokenService.getUserName();
  Future<bool> isLoggedIn() => _tokenService.hasSession();
  Future<bool> isTokenExpired() => _tokenService.isTokenExpired();
  Future<bool> isRefreshTokenExpired() => _tokenService.isRefreshTokenExpired();
  Future<String> refreshToken() => _tokenService.refreshToken();

  Future<List<dynamic>> getVendorMemberships() async {
    return _tokenService.getVendorMemberships();
  }

  Future<List<String>> getUserPermissions() async {
    return _tokenService.getUserPermissions();
  }
}
