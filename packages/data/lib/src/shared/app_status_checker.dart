import 'package:api/api.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'shared_platform_settings_repository.dart';

class AppStatusResult {
  final bool maintenance;
  final bool mustUpdate;
  final bool shouldUpdate;
  final String? storeUrl;
  final String? latestVersion;
  final String? minVersion;

  const AppStatusResult({
    this.maintenance = false,
    this.mustUpdate = false,
    this.shouldUpdate = false,
    this.storeUrl,
    this.latestVersion,
    this.minVersion,
  });
}

/// Calls the public app-version-check endpoint for the given [appType] and maps
/// the response. Returns null when the check itself fails (offline/backend down)
/// so callers can fail open and let the app's normal error states handle it.
Future<AppStatusResult?> checkAppStatus(
  SharedPlatformSettingsRepository repo, {
  AppVersionCheckDtoAppTypeEnum appType =
      AppVersionCheckDtoAppTypeEnum.customer,
}) async {
  try {
    final pkg = await PackageInfo.fromPlatform();
    final raw = await repo.checkAppVersion(
      AppVersionCheckDto(
        (b) => b
          ..platform = defaultTargetPlatform == TargetPlatform.iOS
              ? AppVersionCheckDtoPlatformEnum.ios
              : AppVersionCheckDtoPlatformEnum.android
          ..version = pkg.version
          ..appType = appType,
      ),
    );
    final map =
        raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return AppStatusResult(
      maintenance: map['isMaintenanceMode'] == true,
      mustUpdate: map['mustUpdate'] == true,
      shouldUpdate: map['shouldUpdate'] == true,
      storeUrl: map['storeUrl']?.toString(),
      latestVersion: map['latestVersion']?.toString(),
      minVersion: map['minVersion']?.toString(),
    );
  } catch (_) {
    return null;
  }
}
