import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';

class OtlobNotificationActionItem {
  final String label;
  final IconData? icon;
  final Widget? iconWidget;
  final bool isPrimary;
  final bool isDestructive;
  final bool isLoading;
  final VoidCallback? onPressed;

  const OtlobNotificationActionItem({
    required this.label,
    this.icon,
    this.iconWidget,
    this.isPrimary = false,
    this.isDestructive = false,
    this.isLoading = false,
    this.onPressed,
  });
}

class OtlobNotificationMetaChip {
  final String label;
  final IconData? icon;
  final Color? color;

  const OtlobNotificationMetaChip({
    required this.label,
    this.icon,
    this.color,
  });
}

class OtlobNotificationCard extends StatelessWidget {
  final String itemId;
  final String title;
  final String? body;
  final String timeLabel;
  final IconData icon;
  final Widget? iconWidget;
  final Color iconColor;
  final bool isRead;
  final VoidCallback? onTap;
  final VoidCallback? onMarkRead;
  final VoidCallback? onDelete;
  final Future<bool> Function()? confirmDelete;
  final String? markReadTooltip;
  final String? deleteTooltip;
  final String? categoryLabel;
  final List<OtlobNotificationMetaChip> metaChips;
  final List<OtlobNotificationActionItem> actions;

  const OtlobNotificationCard({
    super.key,
    required this.itemId,
    required this.title,
    required this.timeLabel,
    required this.icon,
    this.iconWidget,
    required this.iconColor,
    required this.isRead,
    this.body,
    this.onTap,
    this.onMarkRead,
    this.onDelete,
    this.confirmDelete,
    this.markReadTooltip,
    this.deleteTooltip,
    this.categoryLabel,
    this.metaChips = const [],
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final card = Material(
      color: !isRead
          ? iconColor.withValues(alpha: isDark ? 0.11 : 0.05)
          : colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: !isRead
                  ? iconColor.withValues(alpha: isDark ? 0.45 : 0.35)
                  : colorScheme.outlineVariant.withValues(alpha: 0.45),
              width: !isRead ? 1.2 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: colorScheme.onSurface.withValues(alpha: isDark ? 0.12 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      gradient: LinearGradient(
                        colors: [
                          iconColor.withValues(alpha: 0.2),
                          iconColor.withValues(alpha: 0.07),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: iconColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Center(
                      child: iconWidget ?? Icon(icon, color: iconColor, size: 22),
                    ),
                  ),
                  if (!isRead)
                    PositionedDirectional(
                      top: -2,
                      end: -2,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: iconColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorScheme.surface,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (categoryLabel != null &&
                                  categoryLabel!.trim().isNotEmpty) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: iconColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    categoryLabel!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: !isDark && iconColor == AppColors.primary
                                          ? const Color(0xFF92400E)
                                          : iconColor,
                                    ),
                                  ),
                                ),
                              ],
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: !isRead ? FontWeight.w700 : FontWeight.w500,
                                  height: 1.35,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              timeLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (!isRead && onMarkRead != null) ...[
                              const SizedBox(width: 2),
                              _CompactCardIconButton(
                                icon: Icons.done_rounded,
                                tooltip: markReadTooltip,
                                color: !isDark && iconColor == AppColors.primary
                                    ? const Color(0xFF92400E)
                                    : iconColor,
                                onPressed: onMarkRead!,
                              ),
                            ],
                            if (onDelete != null) ...[
                              const SizedBox(width: 2),
                              _CompactCardIconButton(
                                icon: Icons.delete_outline_rounded,
                                tooltip: deleteTooltip,
                                color: colorScheme.onSurfaceVariant,
                                onPressed: onDelete!,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    if (body != null && body!.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        body!,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: !isRead
                              ? colorScheme.onSurface.withValues(alpha: 0.88)
                              : colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (metaChips.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: metaChips.map((chip) {
                          final chipColor = chip.color ?? colorScheme.primary;
                          final chipTextColor =
                              !isDark && chipColor == AppColors.primary
                                  ? const Color(0xFF92400E)
                                  : chipColor;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: chipColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: chipColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (chip.icon != null) ...[
                                  Icon(chip.icon, size: 12, color: chipTextColor),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    chip.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: chipTextColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: actions
                            .map((action) => _ActionPillButton(action: action))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (onDelete == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: card,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey<String>('notif_dismiss_$itemId'),
        direction: DismissDirection.endToStart,
        confirmDismiss: confirmDelete != null ? (_) => confirmDelete!() : null,
        onDismissed: (_) => onDelete!(),
        background: Container(
          alignment: AlignmentDirectional.centerEnd,
          padding: const EdgeInsetsDirectional.only(end: 20),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.delete_outline_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
        child: card,
      ),
    );
  }
}

class _CompactCardIconButton extends StatelessWidget {
  final IconData icon;
  final String? tooltip;
  final Color color;
  final VoidCallback onPressed;

  const _CompactCardIconButton({
    required this.icon,
    required this.color,
    required this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(icon, size: 17, color: color),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  final OtlobNotificationActionItem action;

  const _ActionPillButton({required this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    if (action.isPrimary) {
      final bg = action.isDestructive ? AppColors.error : colorScheme.primary;
      final fg = action.isDestructive
          ? Colors.white
          : (bg == AppColors.primary ? AppColors.onPrimary : colorScheme.onPrimary);
      return FilledButton(
        onPressed: action.isLoading ? null : action.onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: _ButtonContent(action: action, spinnerColor: fg),
      );
    }

    final fg = action.isDestructive
        ? AppColors.error
        : (!isDark && colorScheme.primary == AppColors.primary
            ? colorScheme.onSurface
            : colorScheme.primary);
    final borderColor = action.isDestructive
        ? AppColors.error.withValues(alpha: 0.4)
        : colorScheme.outlineVariant.withValues(alpha: 0.7);

    return OutlinedButton(
      onPressed: action.isLoading ? null : action.onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: fg,
        side: BorderSide(color: borderColor),
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: _ButtonContent(action: action, spinnerColor: fg),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  final OtlobNotificationActionItem action;
  final Color spinnerColor;

  const _ButtonContent({
    required this.action,
    required this.spinnerColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (action.isLoading) ...[
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(spinnerColor),
            ),
          ),
          const SizedBox(width: 6),
        ] else if (action.iconWidget != null) ...[
          action.iconWidget!,
          const SizedBox(width: 6),
        ] else if (action.icon != null) ...[
          Icon(action.icon, size: 15),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            action.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
