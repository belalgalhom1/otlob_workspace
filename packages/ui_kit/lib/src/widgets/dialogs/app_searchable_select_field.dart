import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_colors.dart';
import 'app_dialog.dart';

/// A selectable option for [AppSearchableSelectField].
class AppSearchableSelectItem<T> {
  final T value;
  final String label;
  final String? subtitle;
  final List<String> searchTerms;
  final IconData? icon;
  final bool isEmphasized;

  const AppSearchableSelectItem({
    required this.value,
    required this.label,
    this.subtitle,
    this.searchTerms = const [],
    this.icon,
    this.isEmphasized = false,
  });

  bool matches(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (label.toLowerCase().contains(normalizedQuery)) return true;
    if (subtitle != null && subtitle!.toLowerCase().contains(normalizedQuery)) {
      return true;
    }
    for (final term in searchTerms) {
      if (term.toLowerCase().contains(normalizedQuery)) return true;
    }
    return false;
  }
}

class _PickerSelection<T> {
  final T value;
  const _PickerSelection(this.value);
}

/// Presentation-only searchable dropdown form field matching [AppDialogStyles].
///
/// Supports nullable value types (`String?`) by wrapping selections internally
/// so choosing an explicit `null` item (e.g., "Home Screen" or "All Variants")
/// is cleanly distinguished from dismissing the picker.
class AppSearchableSelectField<T> extends StatelessWidget {
  final T? value;
  final List<AppSearchableSelectItem<T>> items;
  final ValueChanged<T>? onChanged;
  final String? Function(T?)? validator;
  final String? hintText;
  final String? dialogTitle;
  final String? searchHintText;
  final String? emptyResultsText;
  final IconData? icon;

  const AppSearchableSelectField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.validator,
    this.hintText,
    this.dialogTitle,
    this.searchHintText,
    this.emptyResultsText,
    this.icon,
  });

  AppSearchableSelectItem<T>? _findSelectedItem() {
    for (final item in items) {
      if (item.value == value) return item;
    }
    return null;
  }

  Future<void> _openPicker(
    BuildContext context,
    FormFieldState<T> fieldState,
  ) async {
    if (onChanged == null) return;
    final selected = await showDialog<_PickerSelection<T>>(
      context: context,
      builder: (ctx) => _SearchableSelectDialog<T>(
        title: dialogTitle ?? hintText ?? '',
        searchHintText: searchHintText,
        emptyResultsText: emptyResultsText,
        items: items,
        selectedValue: value,
        icon: icon,
      ),
    );
    if (selected != null) {
      fieldState.didChange(selected.value);
      onChanged!(selected.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = onChanged != null;
    final selectedItem = _findSelectedItem();

    return FormField<T>(
      key: ValueKey<Object?>(value),
      initialValue: value,
      validator: validator,
      builder: (fieldState) {
        final displayText = selectedItem?.label ?? hintText ?? '';
        final hasSelection = selectedItem != null;

        return InkWell(
          onTap: isEnabled ? () => _openPicker(context, fieldState) : null,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            isEmpty: !hasSelection,
            // Do not pass hintText to InputDecoration: InputDecorator paints
            // its own hint when isEmpty is true, which overlaps with `child`.
            decoration: AppDialogStyles.inputDecoration(
              context,
              icon: icon,
              errorText: fieldState.errorText,
              suffixIcon: Icon(
                LucideIcons.chevronDown,
                size: 18,
                color: isEnabled
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
              ),
            ).copyWith(enabled: isEnabled),
            child: Text(
              displayText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: hasSelection ? 14 : 13.5,
                fontWeight: hasSelection
                    ? (selectedItem.isEmphasized
                        ? FontWeight.w600
                        : FontWeight.w500)
                    : FontWeight.w400,
                color: !isEnabled
                    ? theme.colorScheme.onSurface.withValues(alpha: 0.55)
                    : (hasSelection
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.65)),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchableSelectDialog<T> extends StatefulWidget {
  final String title;
  final String? searchHintText;
  final String? emptyResultsText;
  final List<AppSearchableSelectItem<T>> items;
  final T? selectedValue;
  final IconData? icon;

  const _SearchableSelectDialog({
    required this.title,
    required this.items,
    required this.selectedValue,
    this.searchHintText,
    this.emptyResultsText,
    this.icon,
  });

  @override
  State<_SearchableSelectDialog<T>> createState() =>
      _SearchableSelectDialogState<T>();
}

class _SearchableSelectDialogState<T>
    extends State<_SearchableSelectDialog<T>> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final normalized = _query.trim().toLowerCase();
    final filtered = widget.items
        .where((item) => item.matches(normalized))
        .toList();

    final searchHint = widget.searchHintText ??
        (isAr ? 'ابحث هنا...' : 'Search...');
    final emptyText = widget.emptyResultsText ??
        (isAr ? 'لا توجد نتائج مطابقة' : 'No matching results');

    return Dialog(
      backgroundColor: AppDialogStyles.backgroundColor(context),
      insetPadding: AppDialogStyles.dialogInsetPadding(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDialogStyles.dialogRadius(context)),
        side: BorderSide(color: AppDialogStyles.borderColor(context)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: AppDialogStyles.availableHeight(
            context,
            maxHeight: 540,
            minHeight: 280,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  if (widget.icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.icon,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.pop(context),
                    splashRadius: 20,
                  ),
                ],
              ),
            ),

            // Search input
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: AppDialogStyles.inputDecoration(
                  context,
                  hintText: searchHint,
                  icon: LucideIcons.search,
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          splashRadius: 18,
                        )
                      : null,
                ),
              ),
            ),

            Divider(
              height: 1,
              color: AppDialogStyles.borderColor(context),
            ),

            // Filtered list
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 36,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.searchX,
                            size: 28,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            emptyText,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final isSelected = item.value == widget.selectedValue;
                        return Material(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: () => Navigator.pop(
                              context,
                              _PickerSelection<T>(item.value),
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 46),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    if (item.icon != null) ...[
                                      Icon(
                                        item.icon,
                                        size: 17,
                                        color: isSelected
                                            ? AppColors.primary
                                            : theme.colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            item.label,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              fontSize: 14,
                                              fontWeight: (isSelected ||
                                                      item.isEmphasized)
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: theme.colorScheme.onSurface,
                                            ),
                                          ),
                                          if (item.subtitle != null &&
                                              item.subtitle!.trim().isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Text(
                                                item.subtitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  fontSize: 12,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected) ...[
                                      const SizedBox(width: 8),
                                      const Icon(
                                        LucideIcons.check,
                                        size: 18,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Presentation-only searchable multi-select form field matching
/// [AppDialogStyles] and [AppSearchableSelectField].
///
/// Renders selected values as compact removable chips inside the field and
/// opens a searchable dialog with checkboxes, quick Select All / Clear actions,
/// and a confirm footer.
class AppSearchableMultiSelectField<T> extends StatelessWidget {
  final List<T> values;
  final List<AppSearchableSelectItem<T>> items;
  final ValueChanged<List<T>>? onChanged;
  final String? Function(List<T>?)? validator;
  final String? hintText;
  final String? dialogTitle;
  final String? searchHintText;
  final String? emptyResultsText;
  final String? confirmLabel;
  final String? cancelLabel;
  final String? selectAllLabel;
  final String? clearAllLabel;
  final IconData? icon;

  const AppSearchableMultiSelectField({
    super.key,
    required this.values,
    required this.items,
    required this.onChanged,
    this.validator,
    this.hintText,
    this.dialogTitle,
    this.searchHintText,
    this.emptyResultsText,
    this.confirmLabel,
    this.cancelLabel,
    this.selectAllLabel,
    this.clearAllLabel,
    this.icon,
  });

  List<AppSearchableSelectItem<T>> _selectedItemsInOrder() {
    final selectedSet = values.toSet();
    return items.where((item) => selectedSet.contains(item.value)).toList();
  }

  Future<void> _openPicker(
    BuildContext context,
    FormFieldState<List<T>> fieldState,
  ) async {
    if (onChanged == null) return;
    final selected = await showDialog<List<T>>(
      context: context,
      builder: (ctx) => _SearchableMultiSelectDialog<T>(
        title: dialogTitle ?? hintText ?? '',
        searchHintText: searchHintText,
        emptyResultsText: emptyResultsText,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        selectAllLabel: selectAllLabel,
        clearAllLabel: clearAllLabel,
        items: items,
        initialValues: values,
        icon: icon,
      ),
    );
    if (selected != null) {
      fieldState.didChange(selected);
      onChanged!(selected);
    }
  }

  void _removeValue(T valueToRemove, FormFieldState<List<T>> fieldState) {
    if (onChanged == null) return;
    final next = values.where((v) => v != valueToRemove).toList();
    fieldState.didChange(next);
    onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEnabled = onChanged != null;
    final selectedItems = _selectedItemsInOrder();
    final keySignature = Object.hashAll(selectedItems.map((e) => e.value));

    return FormField<List<T>>(
      key: ValueKey<int>(keySignature),
      initialValue: List<T>.unmodifiable(values),
      validator: validator,
      builder: (fieldState) {
        final hasSelection = selectedItems.isNotEmpty;

        return InkWell(
          onTap: isEnabled ? () => _openPicker(context, fieldState) : null,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            isEmpty: !hasSelection,
            decoration: AppDialogStyles.inputDecoration(
              context,
              icon: icon,
              errorText: fieldState.errorText,
              suffixIcon: Icon(
                LucideIcons.chevronDown,
                size: 18,
                color: isEnabled
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
              ),
            ).copyWith(enabled: isEnabled),
            child: !hasSelection
                ? Text(
                    hintText ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.65),
                    ),
                  )
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: selectedItems.map((item) {
                      final accent = item.isEmphasized
                          ? const Color(0xFF0D9488)
                          : AppColors.primary;
                      final chipBg = accent.withValues(
                        alpha: isDark ? 0.2 : 0.12,
                      );
                      final chipBorder = accent.withValues(
                        alpha: isDark ? 0.45 : 0.3,
                      );
                      final chipFg = isDark
                          ? Color.lerp(accent, Colors.white, 0.42)!
                          : Color.lerp(accent, Colors.black, 0.22)!;

                      return Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          8,
                          4,
                          4,
                          4,
                        ),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: chipBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item.icon != null) ...[
                              Icon(item.icon, size: 13, color: chipFg),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: chipFg,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            if (isEnabled) ...[
                              const SizedBox(width: 2),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () =>
                                    _removeValue(item.value, fieldState),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    LucideIcons.x,
                                    size: 13,
                                    color: chipFg.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        );
      },
    );
  }
}

class _SearchableMultiSelectDialog<T> extends StatefulWidget {
  final String title;
  final String? searchHintText;
  final String? emptyResultsText;
  final String? confirmLabel;
  final String? cancelLabel;
  final String? selectAllLabel;
  final String? clearAllLabel;
  final List<AppSearchableSelectItem<T>> items;
  final List<T> initialValues;
  final IconData? icon;

  const _SearchableMultiSelectDialog({
    required this.title,
    required this.items,
    required this.initialValues,
    this.searchHintText,
    this.emptyResultsText,
    this.confirmLabel,
    this.cancelLabel,
    this.selectAllLabel,
    this.clearAllLabel,
    this.icon,
  });

  @override
  State<_SearchableMultiSelectDialog<T>> createState() =>
      _SearchableMultiSelectDialogState<T>();
}

class _SearchableMultiSelectDialogState<T>
    extends State<_SearchableMultiSelectDialog<T>> {
  final TextEditingController _searchController = TextEditingController();
  late Set<T> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected = widget.initialValues.toSet();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggle(T value) {
    setState(() {
      if (_selected.contains(value)) {
        _selected.remove(value);
      } else {
        _selected.add(value);
      }
    });
  }

  List<T> _orderedSelectedValues() {
    return widget.items
        .where((item) => _selected.contains(item.value))
        .map((item) => item.value)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final normalized = _query.trim().toLowerCase();
    final filtered = widget.items
        .where((item) => item.matches(normalized))
        .toList();

    final searchHint =
        widget.searchHintText ?? (isAr ? 'ابحث هنا...' : 'Search...');
    final emptyText = widget.emptyResultsText ??
        (isAr ? 'لا توجد نتائج مطابقة' : 'No matching results');
    final confirmText = widget.confirmLabel ?? (isAr ? 'تأكيد' : 'Apply');
    final cancelText = widget.cancelLabel ?? (isAr ? 'إلغاء' : 'Cancel');
    final selectAllText =
        widget.selectAllLabel ?? (isAr ? 'تحديد الكل' : 'Select All');
    final clearAllText = widget.clearAllLabel ?? (isAr ? 'مسح' : 'Clear');
    final allSelected =
        widget.items.isNotEmpty && _selected.length == widget.items.length;

    return Dialog(
      backgroundColor: AppDialogStyles.backgroundColor(context),
      insetPadding: AppDialogStyles.dialogInsetPadding(context),
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.circular(AppDialogStyles.dialogRadius(context)),
        side: BorderSide(color: AppDialogStyles.borderColor(context)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: AppDialogStyles.availableHeight(
            context,
            maxHeight: 580,
            minHeight: 300,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
              child: Row(
                children: [
                  if (widget.icon != null) ...[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.icon,
                        size: 18,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.pop(context),
                    splashRadius: 20,
                  ),
                ],
              ),
            ),

            // Search input
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v),
                decoration: AppDialogStyles.inputDecoration(
                  context,
                  hintText: searchHint,
                  icon: LucideIcons.search,
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          splashRadius: 18,
                        )
                      : null,
                ),
              ),
            ),

            // Selection counter + quick actions
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isAr
                          ? 'تم اختيار ${_selected.length}'
                          : '${_selected.length} selected',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!allSelected)
                    TextButton(
                      onPressed: () => setState(() {
                        _selected =
                            widget.items.map((item) => item.value).toSet();
                      }),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        selectAllText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (_selected.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: () => setState(() => _selected.clear()),
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurfaceVariant,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        clearAllText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Divider(
              height: 1,
              color: AppDialogStyles.borderColor(context),
            ),

            // Filtered multi-select list
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 36,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.searchX,
                            size: 28,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            emptyText,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final isSelected = _selected.contains(item.value);
                        return Material(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: () => _toggle(item.value),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 140),
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.primary
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.primary
                                              : theme.colorScheme.outline
                                                  .withValues(alpha: 0.65),
                                          width: 1.6,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: isSelected
                                          ? const Icon(
                                              LucideIcons.check,
                                              size: 13,
                                              color: AppColors.onPrimary,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    if (item.icon != null) ...[
                                      Icon(
                                        item.icon,
                                        size: 17,
                                        color: isSelected
                                            ? AppColors.primary
                                            : theme
                                                .colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            item.label,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              fontSize: 14,
                                              fontWeight: (isSelected ||
                                                      item.isEmphasized)
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                          ),
                                          if (item.subtitle != null &&
                                              item.subtitle!.trim().isNotEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Text(
                                                item.subtitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  fontSize: 12,
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),

            Divider(
              height: 1,
              color: AppDialogStyles.borderColor(context),
            ),

            // Footer
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(cancelText),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, _orderedSelectedValues()),
                    icon: const Icon(LucideIcons.check, size: 16),
                    label: Text(
                      _selected.isNotEmpty
                          ? '$confirmText (${_selected.length})'
                          : confirmText,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
