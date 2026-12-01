import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// Consistent branded pull-to-refresh wrapper using Otlob primary accent colors.
class AppRefreshIndicator extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final ScrollNotificationPredicate notificationPredicate;

  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.notificationPredicate = defaultScrollNotificationPredicate,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.primary,
      backgroundColor: isDark ? const Color(0xFF182235) : Colors.white,
      notificationPredicate: notificationPredicate,
      child: child,
    );
  }
}

/// Wraps a non-scrollable empty, error, or loading placeholder so that dragging
/// down inside a [RefreshIndicator] / [AppRefreshIndicator] always triggers a
/// refresh even when the screen has zero items.
class PullToRefreshStateBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const PullToRefreshStateBox({
    super.key,
    required this.child,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
              minHeight: constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : 240,
            ),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}
