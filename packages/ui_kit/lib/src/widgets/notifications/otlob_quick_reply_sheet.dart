import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../chat/quick_reply_chips.dart';

Future<bool?> showOtlobQuickReplySheet({
  required BuildContext context,
  required String title,
  required String composerHint,
  required String sendLabel,
  required Future<String?> Function(String text) onSend,
  String? subtitle,
  String? incomingMessagePreview,
  String? openChatLabel,
  VoidCallback? onOpenChat,
  List<QuickReplyChipItem> quickSuggestions = const [],
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => OtlobQuickReplySheet(
      title: title,
      subtitle: subtitle,
      incomingMessagePreview: incomingMessagePreview,
      composerHint: composerHint,
      sendLabel: sendLabel,
      openChatLabel: openChatLabel,
      onOpenChat: onOpenChat,
      quickSuggestions: quickSuggestions,
      onSend: onSend,
    ),
  );
}

class OtlobQuickReplySheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String? incomingMessagePreview;
  final String composerHint;
  final String sendLabel;
  final String? openChatLabel;
  final VoidCallback? onOpenChat;
  final List<QuickReplyChipItem> quickSuggestions;

  /// Returns `null` on success, or an error string to keep the sheet open.
  final Future<String?> Function(String text) onSend;

  const OtlobQuickReplySheet({
    super.key,
    required this.title,
    required this.composerHint,
    required this.sendLabel,
    required this.onSend,
    this.subtitle,
    this.incomingMessagePreview,
    this.openChatLabel,
    this.onOpenChat,
    this.quickSuggestions = const [],
  });

  @override
  State<OtlobQuickReplySheet> createState() => _OtlobQuickReplySheetState();
}

class _OtlobQuickReplySheetState extends State<OtlobQuickReplySheet> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    final errorMessage = await widget.onSend(text);
    if (!mounted) return;

    if (errorMessage == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _sending = false;
        _error = errorMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.onOpenChat != null && widget.openChatLabel != null)
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop(false);
                        widget.onOpenChat!();
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(widget.openChatLabel!),
                    ),
                ],
              ),
              if (widget.incomingMessagePreview != null &&
                  widget.incomingMessagePreview!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.sm + 4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: AppRadius.smRadius,
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    widget.incomingMessagePreview!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.85),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (widget.quickSuggestions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                QuickReplyChips(
                  chips: widget.quickSuggestions,
                  onSelected: (chipText) {
                    _controller.value = TextEditingValue(
                      text: chipText,
                      selection: TextSelection.collapsed(
                        offset: chipText.length,
                      ),
                    );
                    _focusNode.requestFocus();
                    setState(() {});
                  },
                ),
              ],
              if (_error != null && _error!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 4,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: AppRadius.smRadius,
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm + 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: true,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: widget.composerHint,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdRadius,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed:
                        _sending || _controller.text.trim().isEmpty ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.primary == AppColors.primary
                          ? AppColors.onPrimary
                          : colorScheme.onPrimary,
                      minimumSize: const Size(52, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.mdRadius,
                      ),
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Tooltip(
                            message: widget.sendLabel,
                            child: const Icon(Icons.send_rounded, size: 20),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
