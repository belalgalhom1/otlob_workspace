import 'package:intl/intl.dart' hide TextDirection;
import 'package:vendor/core/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/vendors/presentation/widgets/merchant_design_system.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:data/data.dart';
import 'package:api/api.dart';
import 'package:vendor/core/utils/error_utils.dart';

class ManualTransactionDialog extends ConsumerStatefulWidget {
  final String entityId;
  final bool isVendor;
  final double? currentBalance;
  final String? entityName;

  const ManualTransactionDialog({
    super.key,
    required this.entityId,
    required this.isVendor,
    this.currentBalance,
    this.entityName,
  });

  @override
  ConsumerState<ManualTransactionDialog> createState() =>
      _ManualTransactionDialogState();
}

class _ManualTransactionDialogState
    extends ConsumerState<ManualTransactionDialog> {
  static final _moneyFmt = NumberFormat('#,##0.00', 'en_US');
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  String _type = 'PAYOUT';
  bool _submitting = false;
  String? _error;
  bool _isDriverManager = false;

  int get _vendorSign => _type == 'TOP_UP' ? 1 : -1;

  @override
  void initState() {
    super.initState();
    _amountController.addListener(() {
      if (mounted) setState(() {});
    });
    _checkRole();
  }

  Future<void> _checkRole() async {
    final authRepo = ref.read(sharedAuthRepositoryProvider);
    final role = await authRepo.getUserRole();
    if (role == 'DRIVER_MANAGER' && mounted) {
      setState(() {
        _isDriverManager = true;
        _type = 'PENALTY';
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _process() async {
    final l10n = AppLocalizations.of(context)!;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount % 1 != 0 || amount <= 0) {
      setState(() {
        _submitting = false;
        _error = l10n.failedWithError(l10n.invalidAmount);
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final repo = ref.read(adminWalletRepositoryProvider);
    try {
      final trimmedNote = _descController.text.trim();
      final effectiveAmount = widget.isVendor ? amount * _vendorSign : amount;
      final dto = ProcessManualTransactionDto((b) => b
        ..type = _type
        ..amount = effectiveAmount
        ..description = _descController.text
        ..note = trimmedNote.isNotEmpty ? trimmedNote : null
      );

      if (widget.isVendor) {
        await repo.walletProcessVendorTransaction(
          vendorId: widget.entityId,
          processManualTransactionDto: dto,
        );
      } else {
        await repo.walletProcessDriverTransaction(
          driverId: widget.entityId,
          processManualTransactionDto: dto,
        );
      }

      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.transactionProcessed),
          backgroundColor: MerchantColors.emerald,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = ErrorUtils.translate(context, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currency = isAr ? 'ج.م' : 'EGP';

    String getTranslatedType(String type) {
      final suffix = widget.isVendor
          ? (type == 'TOP_UP'
              ? (isAr ? ' (إضافة +)' : ' (Credit +)')
              : (isAr ? ' (خصم -)' : ' (Debit -)'))
          : '';
      switch (type) {
        case 'PAYOUT':
          return '${l10n.payout}$suffix';
        case 'REFUND':
          return '${l10n.refund}$suffix';
        case 'TOP_UP':
          return '${l10n.topUp}$suffix';
        case 'PENALTY':
          return '${isAr ? 'جزاء / عقوبة' : l10n.penalty}$suffix';
        case 'CASH_COLLECTION':
          return '${l10n.cashCollection}$suffix';
        default:
          return type;
      }
    }

    final availableTypes = _isDriverManager
        ? ['PENALTY']
        : [
            'PAYOUT',
            'REFUND',
            'TOP_UP',
            'PENALTY',
            'CASH_COLLECTION',
          ];

    final title = _isDriverManager
        ? (isAr ? 'تطبيق جزاء / عقوبة على السائق' : 'Apply Driver Penalty')
        : (widget.isVendor ? l10n.adjustWalletVendor : l10n.adjustWalletDriver);

    final parsedAmount = double.tryParse(_amountController.text.trim()) ?? 0;
    final previewDelta = widget.isVendor
        ? parsedAmount * _vendorSign
        : (_type == 'PENALTY' ? -parsedAmount : parsedAmount);
    final projectedBalance = widget.currentBalance != null
        ? widget.currentBalance! + previewDelta
        : null;
    final isProjectedNegative =
        projectedBalance != null && projectedBalance < 0;

    return AppDialog(
      maxWidth: 500,
      canPop: !_submitting,
      header: AppDialogHeader(
        icon: LucideIcons.wallet,
        accentColor:
            _type == 'PENALTY' ? MerchantColors.rose : AppColors.primary,
        title: title,
        subtitle: _isDriverManager
            ? (isAr
                ? 'مسؤول السائقين مصرح له بخصم الجزاءات فقط'
                : 'Driver managers may only apply penalties')
            : widget.entityName,
        isCloseDisabled: _submitting,
        onClose: () => Navigator.pop(context, false),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null && _error!.trim().isNotEmpty) ...[
            AppDialogErrorBanner(message: _error!),
            const SizedBox(height: 16),
          ],
          AppFieldLabel(label: l10n.transactionType, isRequired: true),
          DropdownButtonFormField<String>(
            initialValue: _type,
            isExpanded: true,
            dropdownColor: AppDialogStyles.dropdownColor(context),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: theme.colorScheme.onSurface,
            ),
            items: availableTypes
                .map(
                  (t) => DropdownMenuItem(
                    value: t,
                    child: Text(
                      getTranslatedType(t),
                      softWrap: true,
                    ),
                  ),
                )
                .toList(),
            onChanged: (_isDriverManager || _submitting)
                ? null
                : (v) => setState(() => _type = v!),
            decoration: AppDialogStyles.inputDecoration(
              context,
              hintText: l10n.transactionType,
              icon: LucideIcons.arrowRightLeft,
              helperText: _isDriverManager
                  ? (isAr
                      ? 'مسؤول السائقين مصرح له بخصم الجزاءات فقط'
                      : 'Driver managers may only apply penalties')
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          AppFieldLabel(label: '${l10n.amount} ($currency)', isRequired: true),
          TextField(
            key: const ValueKey('manual_tx_amount'),
            controller: _amountController,
            enabled: !_submitting,
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: false),
            decoration: AppDialogStyles.inputDecoration(
              context,
              hintText: '0',
              icon: LucideIcons.banknote,
              suffixText: currency,
              helperText: _type == 'PENALTY'
                  ? (widget.isVendor
                      ? (isAr
                          ? 'سيتم خصم هذا المبلغ من محفظة المتجر'
                          : 'This amount will be deducted from the store wallet')
                      : (isAr
                          ? 'سيتم خصم هذا المبلغ من محفظة السائق'
                          : 'This amount will be deducted from driver wallet'))
                  : null,
            ),
          ),
          if (widget.currentBalance != null && projectedBalance != null) ...[
            const SizedBox(height: 14),
            Container(
              key: const ValueKey('wallet_live_preview_box'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? MerchantColors.navy800.withValues(alpha: 0.78)
                    : MerchantColors.slate100,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isProjectedNegative
                      ? MerchantColors.rose.withValues(alpha: 0.5)
                      : MerchantColors.hairlineBorder(context),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isAr ? 'الرصيد الحالي' : 'Current Balance',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: MerchantColors.mutedText(context),
                        ),
                      ),
                      Text(
                        '${_moneyFmt.format(widget.currentBalance)} $currency',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: MerchantColors.tabularNums,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          isAr
                              ? 'الرصيد المتوقع بعد العملية'
                              : 'Expected Balance After',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: MerchantColors.mutedText(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_moneyFmt.format(projectedBalance)} $currency${isProjectedNegative ? (isAr ? ' (سالب!)' : ' (Negative!)') : ''}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          fontFeatures: MerchantColors.tabularNums,
                          color: isProjectedNegative
                              ? MerchantColors.rose
                              : MerchantColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          AppFieldLabel(label: l10n.descriptionOptional),
          TextField(
            controller: _descController,
            enabled: !_submitting,
            minLines: 2,
            maxLines: 3,
            decoration: AppDialogStyles.inputDecoration(
              context,
              hintText: l10n.descriptionOptional,
              isMultiline: true,
            ),
          ),
        ],
      ),
      footer: AppDialogFooter(
        cancelLabel: l10n.cancelAction,
        onCancel: () => Navigator.pop(context, false),
        confirmLabel: l10n.processAction,
        confirmIcon: LucideIcons.checkCircle2,
        isDestructive: _type == 'PENALTY',
        isLoading: _submitting,
        onConfirm: _process,
      ),
    );
  }
}
