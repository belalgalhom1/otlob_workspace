import 'package:api/api.dart';
import 'package:dio/dio.dart';
import 'response_parser.dart';

class SharedUserRepository {
  final UsersApi _api;
  SharedUserRepository(this._api);

  Future<dynamic> getUser() async {
    final response = await _api.usersControllerGetUser();
    return ResponseParser.parse(response);
  }

  Future<dynamic> updateUser(UpdateUserDto updateUserDto) async {
    final response = await _api.usersControllerUpdateUser(
      updateUserDto: updateUserDto
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> changePassword(String currentPassword, String newPassword) async {
    final response = await _api.usersControllerChangePassword(
      changePasswordDto: ChangePasswordDto((b) => b
        ..currentPassword = currentPassword
        ..newPassword = newPassword
      )
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> setPassword(String newPassword) async {
    final response = await _api.usersControllerSetPassword(
      setPasswordDto: SetPasswordDto((b) => b..newPassword = newPassword),
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> requestEmailChange(
    String newEmail, {
    String? currentPassword,
  }) async {
    final response = await _api.usersControllerRequestEmailChange(
      requestEmailChangeDto: RequestEmailChangeDto(
        (b) {
          b.newEmail = newEmail;
          if (currentPassword != null && currentPassword.isNotEmpty) {
            b.currentPassword = currentPassword;
          }
        },
      ),
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> verifyEmailChange({
    required String newEmail,
    required String code,
  }) async {
    final response = await _api.usersControllerVerifyEmailChange(
      verifyEmailChangeDto: VerifyEmailChangeDto(
        (b) => b
          ..newEmail = newEmail
          ..code = code,
      ),
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> uploadAvatar(MultipartFile file) async {
    final response = await _api.usersControllerUploadAvatar(file: file);
    return ResponseParser.parse(response);
  }

  Future<dynamic> deleteAvatar() async {
    final response = await _api.usersControllerDeleteAvatar();
    return ResponseParser.parse(response);
  }

  Future<dynamic> deleteAccount() async {
    final response = await _api.usersControllerDeleteAccount();
    return ResponseParser.parse(response);
  }

  Future<UserNotificationSettingsResponseDto> updateNotificationSettings(
    UpdateNotificationSettingsDto dto,
  ) async {
    final response = await _api.usersControllerUpdateNotificationSettings(
      updateNotificationSettingsDto: dto,
    );
    return ResponseParser.parseTyped(
      response,
      UserNotificationSettingsResponseDto.serializer,
    );
  }

  Future<UserNotificationSettingsResponseDto> getNotificationSettings() async {
    final response = await _api.usersControllerGetNotificationSettings();
    return ResponseParser.parseTyped(
      response,
      UserNotificationSettingsResponseDto.serializer,
    );
  }
}
