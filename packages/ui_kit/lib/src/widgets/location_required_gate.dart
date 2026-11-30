import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';

/// App-level gate that blocks the whole app until the device's location
/// services are turned ON.
///
/// It keeps [child] (the app's Navigator) mounted underneath and only overlays
/// the blocking screen when the location service is disabled, so navigation
/// state survives a settings round-trip. The check re-runs automatically when
/// the app resumes (e.g. the user returns from the system location settings).
class LocationRequiredGate extends StatefulWidget {
  const LocationRequiredGate({
    super.key,
    required this.child,
    this.title,
    this.message,
    this.buttonLabel,
  });

  final Widget child;
  final String? title;
  final String? message;
  final String? buttonLabel;

  @override
  State<LocationRequiredGate> createState() => _LocationRequiredGateState();
}

class _LocationRequiredGateState extends State<LocationRequiredGate>
    with WidgetsBindingObserver {
  bool? _serviceEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _check();
    }
  }

  Future<void> _check() async {
    // The platform call can hang indefinitely on some devices (observed on
    // MIUI with location in a bad state). Bound it and fail OPEN: an
    // unresolved check must never brick the app behind a bare spinner —
    // location is only actually required once the driver goes online.
    bool? enabled;
    try {
      enabled = await Geolocator.isLocationServiceEnabled().timeout(
        const Duration(seconds: 8),
        onTimeout: () => true,
      );
    } catch (_) {
      enabled = true;
    }
    if (mounted && enabled != _serviceEnabled) {
      setState(() => _serviceEnabled = enabled);
    }
  }

  Future<void> _openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = _serviceEnabled;

    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: enabled != false,
          child: widget.child,
        ),
        if (enabled == false)
          Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 48)
                          .clamp(0.0, double.infinity),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 112,
                            height: 112,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.primary,
                            ),
                            child: const Icon(
                              LucideIcons.mapPin,
                              size: 56,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                        Builder(
                          builder: (context) {
                            final isAr = Localizations.maybeLocaleOf(
                                      context,
                                    )?.languageCode ==
                                'ar';
                            return Column(
                              children: [
                                Text(
                                  widget.title ??
                                      (isAr
                                          ? 'تفعيل الموقع مطلوب'
                                          : 'Location required'),
                                  textAlign: TextAlign.center,
                                  style:
                                      theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  widget.message ??
                                      (isAr
                                          ? 'يرجى تفعيل خدمات الموقع للمتابعة.'
                                          : 'Please enable location services to continue.'),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 28),
                                FilledButton(
                                  onPressed: _openLocationSettings,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 14,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        LucideIcons.navigation,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          widget.buttonLabel ??
                                              (isAr
                                                  ? 'تفعيل الموقع'
                                                  : 'Enable location'),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}