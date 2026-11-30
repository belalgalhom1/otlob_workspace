import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';
import '../dialogs/app_dialog.dart';

enum AvatarAction { upload, remove }

/// Presentation-only bottom sheet offering "Change Profile Picture" and
/// (when an avatar is currently set) "Remove Profile Picture" with a
/// destructive confirmation dialog.
class AvatarActionsSheet {
  AvatarActionsSheet._();

  static Future<AvatarAction?> show(
    BuildContext context, {
    required bool hasAvatar,
  }) async {
    if (!hasAvatar) {
      return AvatarAction.upload;
    }

    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);

    final selected = await showModalBottomSheet<AvatarAction>(
      context: context,
      useSafeArea: true,
      backgroundColor: theme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: theme.dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  isAr ? 'الصورة الشخصية' : 'Profile Picture',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  key: const ValueKey('avatar_action_upload'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.camera,
                      size: 20,
                      color: AppColors.primary,
                    ),
                  ),
                  title: Text(
                    isAr ? 'تغيير الصورة الشخصية' : 'Change Profile Picture',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetCtx).pop(AvatarAction.upload),
                ),
                const SizedBox(height: 6),
                ListTile(
                  key: const ValueKey('avatar_action_remove'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.trash2,
                      size: 20,
                      color: AppColors.error,
                    ),
                  ),
                  title: Text(
                    isAr ? 'إزالة الصورة الشخصية' : 'Remove Profile Picture',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.error,
                    ),
                  ),
                  onTap: () => Navigator.of(sheetCtx).pop(AvatarAction.remove),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != AvatarAction.remove) {
      return selected;
    }

    if (!context.mounted) return null;

    final confirmed = await AppConfirmDialog.show(
      context,
      title: isAr ? 'إزالة الصورة الشخصية' : 'Remove Profile Picture',
      message: isAr
          ? 'هل أنت متأكد من رغبتك في إزالة صورتك الشخصية؟'
          : 'Are you sure you want to remove your profile picture?',
      confirmLabel: isAr ? 'إزالة' : 'Remove',
      cancelLabel: isAr ? 'إلغاء' : 'Cancel',
      icon: LucideIcons.trash2,
      confirmIcon: LucideIcons.trash2,
      isDestructive: true,
    );

    return confirmed == true ? AvatarAction.remove : null;
  }
}
