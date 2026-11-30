import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:driver/features/wallet/presentation/wallet_provider.dart';
import 'package:driver/core/providers/configuration_provider.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:driver/core/utils/error_utils.dart';
import 'package:ui_kit/ui_kit.dart' show MediaPermissionHelper;
import 'dart:io';

class TopUpBottomSheet extends ConsumerStatefulWidget {
  final List<dynamic> platformWallets;
  final Future<XFile?> Function(ImageSource source)? imagePicker;

  const TopUpBottomSheet({
    super.key,
    required this.platformWallets,
    this.imagePicker,
  });

  @override
  ConsumerState<TopUpBottomSheet> createState() => _TopUpBottomSheetState();
}

class _TopUpBottomSheetState extends ConsumerState<TopUpBottomSheet> {
  final _amountController = TextEditingController();
  String? _selectedWalletId;
  File? _receiptImage;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.platformWallets.isNotEmpty) {
      _selectedWalletId = widget.platformWallets.first['id'];
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile;
      if (widget.imagePicker != null) {
        pickedFile = await widget.imagePicker!(source);
      } else {
        final picker = ImagePicker();
        pickedFile = await picker.pickImage(
          source: source,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 80,
        );
      }
      if (pickedFile != null && mounted) {
        setState(() {
          _receiptImage = File(pickedFile!.path);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        MediaPermissionHelper.handlePickerError(e, context: context);
      }
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final amountText = _amountController.text.trim();
    if (amountText.isEmpty) {
      setState(() {
        _error = l10n.pleaseEnterAmount;
      });
      return;
    }

    final amount = double.tryParse(amountText);
    if (amount == null || amount <= 0 || amount % 1 != 0) {
      setState(() {
        _error = l10n.pleaseEnterValidAmount;
      });
      return;
    }

    if (_selectedWalletId == null) {
      setState(() {
        _error = l10n.pleaseSelectPlatformWallet;
      });
      return;
    }

    if (_receiptImage == null) {
      setState(() {
        _error = l10n.pleaseUploadReceipt;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await ref.read(driverWalletProvider.notifier).requestTopUp(
        platformWalletId: _selectedWalletId!,
        amount: amount,
        imagePath: _receiptImage!.path,
      );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.topUpRequestSubmitted)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ErrorUtils.translate(context, e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildSourceButton({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool emphasized,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = emphasized
        ? colorScheme.primary.withValues(alpha: 0.14)
        : colorScheme.onSurface.withValues(alpha: 0.06);
    final borderColor = emphasized
        ? colorScheme.primary.withValues(alpha: 0.45)
        : colorScheme.outline.withValues(alpha: 0.35);
    final fgColor = emphasized ? colorScheme.primary : colorScheme.onSurface;

    return Expanded(
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: fgColor),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fgColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReceiptPickerSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final cameraLabel = isAr ? 'تصوير بالكاميرا' : 'Take Photo';
    final galleryLabel = isAr ? 'من المعرض' : 'Gallery';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.45),
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_receiptImage != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                _receiptImage!,
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.receipt,
                  size: 20,
                  color: colorScheme.onSurface.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.uploadReceiptImage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              _buildSourceButton(
                key: const ValueKey('top_up_pick_camera'),
                icon: LucideIcons.camera,
                label: cameraLabel,
                onTap: () => _pickImage(ImageSource.camera),
                emphasized: true,
              ),
              const SizedBox(width: 10),
              _buildSourceButton(
                key: const ValueKey('top_up_pick_gallery'),
                icon: LucideIcons.image,
                label: galleryLabel,
                onTap: () => _pickImage(ImageSource.gallery),
                emphasized: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    return Container(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.paddingOf(context).bottom +
            24,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.topUpWallet,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _selectedWalletId,
              decoration: InputDecoration(
                labelText: l10n.selectPlatformWallet,
                border: const OutlineInputBorder(),
              ),
              items: widget.platformWallets.map((wallet) {
                final rawType = (wallet['type'] ?? '').toString().toUpperCase();
                final friendlyType = rawType.contains('INSTAPAY')
                    ? (isAr ? 'إنستا باي' : 'InstaPay')
                    : (isAr ? 'محفظة إلكترونية' : 'Mobile Wallet');
                final number = wallet['number']?.toString() ?? '';
                return DropdownMenuItem<String>(
                  value: wallet['id'],
                  child: Text(
                    '$friendlyType - $number',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedWalletId = value;
                });
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.amount,
                border: const OutlineInputBorder(),
                suffixText: ref
                        .watch(configurationProvider)
                        .value?['currency']
                        ?.toString() ??
                    'EGP',
              ),
            ),
            const SizedBox(height: 16),
            _buildReceiptPickerSection(context),
            const SizedBox(height: 28),
            if (_error != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.alertCircle,
                    size: 16,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            FilledButton(
              onPressed: _isLoading ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isLoading
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Theme.of(context).colorScheme.onPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(l10n.submitRequest),
            ),
          ],
        ),
      ),
    );
  }
}
