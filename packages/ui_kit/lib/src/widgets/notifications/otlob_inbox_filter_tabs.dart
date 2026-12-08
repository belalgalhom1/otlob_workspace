import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';

class OtlobInboxFilterTabs extends StatelessWidget {
  final bool unreadOnly;
  final int unreadCount;
  final String allLabel;
  final String unreadLabel;
  final String? markAllReadLabel;
  final String? deleteReadLabel;
  final String? clearAllLabel;
  final String? moreActionsTooltip;
  final ValueChanged<bool> onSelectUnreadOnly;
  final VoidCallback? onMarkAllRead;
  final VoidCallback? onDeleteRead;
  final VoidCallback? onClearAll;
  final bool hasItems;
  final bool hasReadItems;
  final Color? accentColor;

  const OtlobInboxFilterTabs({
    super.key,
    required this.unreadOnly,
    required this.unreadCount,
    required this.allLabel,
    required this.unreadLabel,
    required this.onSelectUnreadOnly,
    this.markAllReadLabel,
    this.deleteReadLabel,
    this.clearAllLabel,
    this.moreActionsTooltip,
    this.onMarkAllRead,
    this.onDeleteRead,
    this.onClearAll,
    this.hasItems = true,
    this.hasReadItems = false,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? colorScheme.primary;
    final selectedTextAccent =
        !isDark && accent == AppColors.primary ? const Color(0xFF92400E) : accent;

    final showMenu = (onMarkAllRead != null && unreadCount > 0) ||
        (onDeleteRead != null && hasReadItems) ||
        (onClearAll != null && hasItems);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: AppRadius.smRadius,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SegmentTab(
                      label: allLabel,
                      selected: !unreadOnly,
                      selectedBackground: colorScheme.surface,
                      selectedForeground: selectedTextAccent,
                      unselectedForeground: colorScheme.onSurfaceVariant,
                      onTap: () => onSelectUnreadOnly(false),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _SegmentTab(
                      label: unreadLabel,
                      badgeCount: unreadCount,
                      selected: unreadOnly,
                      selectedBackground: colorScheme.surface,
                      selectedForeground: selectedTextAccent,
                      unselectedForeground: colorScheme.onSurfaceVariant,
                      badgeBackground: accent,
                      badgeForeground: accent == AppColors.primary
                          ? AppColors.onPrimary
                          : Colors.white,
                      onTap: () => onSelectUnreadOnly(true),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (unreadCount > 0 && onMarkAllRead != null) ...[
            const SizedBox(width: AppSpacing.sm),
            IconButton.filledTonal(
              onPressed: onMarkAllRead,
              tooltip: markAllReadLabel ?? allLabel,
              style: IconButton.styleFrom(
                backgroundColor: accent.withValues(alpha: 0.14),
                foregroundColor: selectedTextAccent,
                minimumSize: const Size(40, 40),
              ),
              icon: const Icon(Icons.done_all_rounded, size: 20),
            ),
          ],
          if (showMenu) ...[
            const SizedBox(width: 4),
            PopupMenuButton<String>(
              tooltip: moreActionsTooltip,
              icon: Icon(
                Icons.more_vert_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.mdRadius,
              ),
              onSelected: (value) {
                switch (value) {
                  case 'mark_all':
                    onMarkAllRead?.call();
                    break;
                  case 'delete_read':
                    onDeleteRead?.call();
                    break;
                  case 'clear_all':
                    onClearAll?.call();
                    break;
                }
              },
              itemBuilder: (context) => [
                if (unreadCount > 0 &&
                    onMarkAllRead != null &&
                    markAllReadLabel != null)
                  PopupMenuItem<String>(
                    value: 'mark_all',
                    child: Row(
                      children: [
                        Icon(
                          Icons.done_all_rounded,
                          size: 18,
                          color: selectedTextAccent,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(markAllReadLabel!)),
                      ],
                    ),
                  ),
                if (hasReadItems &&
                    onDeleteRead != null &&
                    deleteReadLabel != null)
                  PopupMenuItem<String>(
                    value: 'delete_read',
                    child: Row(
                      children: [
                        Icon(
                          Icons.cleaning_services_outlined,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(deleteReadLabel!)),
                      ],
                    ),
                  ),
                if (hasItems && onClearAll != null && clearAllLabel != null)
                  PopupMenuItem<String>(
                    value: 'clear_all',
                    child: Row(
                      children: [
                        const Icon(
                          Icons.delete_sweep_outlined,
                          size: 18,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            clearAllLabel!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  final String label;
  final int? badgeCount;
  final bool selected;
  final Color selectedBackground;
  final Color selectedForeground;
  final Color unselectedForeground;
  final Color? badgeBackground;
  final Color? badgeForeground;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.selectedBackground,
    required this.selectedForeground,
    required this.unselectedForeground,
    required this.onTap,
    this.badgeCount,
    this.badgeBackground,
    this.badgeForeground,
  });

  @override
  Widget build(BuildContext context) {
    final hasBadge = badgeCount != null && badgeCount! > 0;
    final badgeText = badgeCount != null && badgeCount! > 99
        ? '99+'
        : '${badgeCount ?? 0}';

    return Material(
      color: selected ? selectedBackground : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.sm - 2),
      elevation: selected ? 0.5 : 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm - 2),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? selectedForeground : unselectedForeground,
                  ),
                ),
              ),
              if (hasBadge) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: selected
                        ? (badgeBackground ?? selectedForeground)
                        : unselectedForeground.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: selected
                          ? (badgeForeground ?? Colors.white)
                          : unselectedForeground,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
