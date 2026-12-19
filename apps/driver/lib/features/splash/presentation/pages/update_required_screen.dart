import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:driver/features/splash/presentation/splash_provider.dart';
import 'package:driver/l10n/app_localizations.dart';

class UpdateRequiredPage extends ConsumerStatefulWidget {
  const UpdateRequiredPage({super.key});

  @override
  ConsumerState<UpdateRequiredPage> createState() => _UpdateRequiredPageState();
}

class _UpdateRequiredPageState extends ConsumerState<UpdateRequiredPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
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
      appType: AppVersionCheckDtoAppTypeEnum.driver,
    ).timeout(const Duration(seconds: 4), onTimeout: () => null);
    if (!mounted || status == null) return;
    if (status.storeUrl != null && status.storeUrl!.trim().isNotEmpty) {
      ref.read(updateStoreUrlProvider.notifier).set(status.storeUrl);
    }
    if (!status.mustUpdate) {
      ref.invalidate(splashProvider);
      context.go('/');
    }
  }

  Future<void> _openStore(BuildContext context) async {
    final url = (ref.read(updateStoreUrlProvider) ?? '').trim();
    if (url.isNotEmpty) {
      await ExternalActionLauncher.openWebUrl(url, context: context);
    } else {
      await _recheckGate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ForceUpdateScreen(
      title: l10n.updateRequiredTitle,
      message: l10n.updateRequiredMessage,
      updateLabel: l10n.updateNow,
      onUpdate: () => _openStore(context),
    );
  }
}
