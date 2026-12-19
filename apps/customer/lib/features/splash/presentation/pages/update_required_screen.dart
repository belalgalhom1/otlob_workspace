import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ui_kit/ui_kit.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/route_paths.dart';

class UpdateRequiredPage extends ConsumerStatefulWidget {
  final String? storeUrl;

  const UpdateRequiredPage({super.key, this.storeUrl});

  @override
  ConsumerState<UpdateRequiredPage> createState() => _UpdateRequiredPageState();
}

class _UpdateRequiredPageState extends ConsumerState<UpdateRequiredPage>
    with WidgetsBindingObserver {
  String? _latestStoreUrl;

  @override
  void initState() {
    super.initState();
    _latestStoreUrl = widget.storeUrl;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recheckGate();
    }
  }

  Future<void> _recheckGate() async {
    final status = await checkAppStatus(
      ref.read(sharedPlatformSettingsRepositoryProvider),
      appType: AppVersionCheckDtoAppTypeEnum.customer,
    ).timeout(const Duration(seconds: 4), onTimeout: () => null);
    if (!mounted || status == null) return;
    if (status.storeUrl != null && status.storeUrl!.trim().isNotEmpty) {
      _latestStoreUrl = status.storeUrl;
    }
    if (!status.mustUpdate) {
      context.go(RoutePaths.splash);
    }
  }

  Future<void> _openStore(BuildContext context) async {
    final url = (_latestStoreUrl ?? widget.storeUrl ?? '').trim();
    if (url.isNotEmpty) {
      await ExternalActionLauncher.openWebUrl(url, context: context);
    } else {
      await _recheckGate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ForceUpdateScreen(
      title: s.updateRequiredTitle,
      message: s.updateRequiredMessage,
      updateLabel: s.updateNow,
      onUpdate: () => _openStore(context),
    );
  }
}
