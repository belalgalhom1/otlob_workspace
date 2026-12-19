import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:core/core.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:vendor/core/providers.dart';
import 'package:intl/intl.dart';
import 'package:vendor/features/chat/presentation/widgets/add_product_in_chat_dialog.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:vendor/core/utils/error_utils.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:api/api.dart';
import 'dart:ui' as ui;

class AdminChatScreen extends ConsumerStatefulWidget {
  final String conversationId;
  final String title;
  final String? avatar;
  final String? phoneNumber;
  final String? vendorName;
  final String? vendorId;
  final String? type;

  const AdminChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.avatar,
    this.phoneNumber,
    this.vendorName,
    this.vendorId,
    this.type,
  });

  @override
  ConsumerState<AdminChatScreen> createState() => _AdminChatScreenState();
}

class _AdminChatScreenState extends ConsumerState<AdminChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<dynamic> _messages = [];
  bool _isLoading = true;
  String? _currentUserId;
  String? _currentUserRole;
  FlutterSoundRecorder? _recorder;
  bool _isRecorderInitialized = false;
  bool _isRecording = false;
  String? _recordingPath;
  StreamSubscription? _recordingSubscription;
  Duration _recordingDuration = Duration.zero;
  final List<double> _waveformSamples = [];

  Map<String, dynamic>? _orderDetails;
  Map<String, dynamic>? _activeTicket;
  bool _isOrderExpanded = false;
  bool _isConversationClosed = false;

  bool _hasMore = true;
  String? _nextCursor;
  bool _isLoadingMore = false;
  dynamic _replyingTo;
  final FocusNode _focusNode = FocusNode();
  PushNotificationService? _pushService;
  late String _suppressedConversationId;

  bool _suppressPredicate(RemoteMessage message) =>
      ParsedNotificationPayload.fromMap(message.data).conversationId ==
      _suppressedConversationId;

  void _onFocusChange() {
    if (_focusNode.hasFocus && _scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted && _scrollController.hasClients) {
          _scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  void _setReplyingTo(dynamic msg) {
    setState(() {
      _replyingTo = msg;
    });
    _focusNode.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyingTo = null;
    });
  }

  @override
  void initState() {
    super.initState();
    _suppressedConversationId = widget.conversationId;
    try {
      _pushService = ref.read(pushNotificationServiceProvider);
      _pushService?.shouldSuppressForeground = _suppressPredicate;
      unawaited(_pushService?.cancelChatNotification(widget.conversationId));
    } catch (_) {}
    _loadUserInfo();
    _setupSocket();
    _loadMessages();
    _loadTicketAndOrderDetails();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant AdminChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _suppressedConversationId = widget.conversationId;
      try {
        unawaited(_pushService?.cancelChatNotification(widget.conversationId));
      } catch (_) {}
      setState(() {
        _messages.clear();
        _isLoading = true;
        _hasMore = true;
        _nextCursor = null;
        _isLoadingMore = false;
        _replyingTo = null;
        _orderDetails = null;
        _activeTicket = null;
        _isOrderExpanded = false;
      });
      _loadMessages();
      _loadTicketAndOrderDetails();
    }
  }

  Future<bool> _ensureRecorderInitialized() async {
    if (_isRecorderInitialized && _recorder != null) {
      return true;
    }

    var status = await ph.Permission.microphone.status;
    if (status != ph.PermissionStatus.granted) {
      status = await ph.Permission.microphone.request();
    }

    if (status != ph.PermissionStatus.granted) {
      if (mounted) {
        final isAr = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'مطلوب إذن الميكروفون لتسجيل الرسائل الصوتية'
                  : 'Microphone permission is required to record voice messages',
            ),
            action: (status.isPermanentlyDenied || status.isRestricted)
                ? SnackBarAction(
                    label: isAr ? 'الإعدادات' : 'Settings',
                    onPressed: ph.openAppSettings,
                  )
                : null,
          ),
        );
      }
      return false;
    }

    _recorder = FlutterSoundRecorder();
    await _recorder!.openRecorder();
    if (!mounted) {
      await _recorder?.closeRecorder();
      _recorder = null;
      return false;
    }
    await _recorder!.setSubscriptionDuration(const Duration(milliseconds: 100));
    if (!mounted) {
      await _recorder?.closeRecorder();
      _recorder = null;
      return false;
    }
    setState(() {
      _isRecorderInitialized = true;
    });
    return true;
  }

  Future<void> _loadUserInfo() async {
    final repository = ref.read(sharedAuthRepositoryProvider);
    final userId = await repository.getUserId();
    final role = await repository.getUserRole();
    if (mounted) {
      setState(() {
        _currentUserId = userId;
        _currentUserRole = role;
      });
    }
  }

  StreamSubscription<dynamic>? _messageSubscription;
  StreamSubscription<dynamic>? _readSubscription;
  StreamSubscription<dynamic>? _closedSubscription;

  void _setupSocket() async {
    await ref.read(socketServiceProvider).init();
    if (!mounted) return;
    _messageSubscription?.cancel();
    _messageSubscription = ref
        .read(socketServiceProvider)
        .onEvent(SocketEvent.chatMessage)
        .listen((data) {
          debugPrint('📥 Admin Socket Message Received: $data');
          if (mounted && data['conversationId'] == widget.conversationId) {
            if (data['senderId']?.toString() != _currentUserId?.toString()) {
              debugPrint('✅ Adding real-time message to admin list');
              setState(() {
                // Check for duplicates
                if (!_messages.any(
                  (m) => m['id']?.toString() == data['messageId']?.toString(),
                )) {
                  _messages.insert(0, {
                    'id': data['messageId'],
                    'text': data['text'],
                    'type': data['type'] ?? 'TEXT',
                    'mediaUrl': data['mediaUrl'],
                    'metadata': data['metadata'],
                    'replyTo': data['replyTo'],
                    'sender': {
                      'id': data['senderId'],
                      'role': data['senderRole'] ?? 'CUSTOMER',
                      'name': data['senderName'] ?? 'Customer',
                      'title': data['senderTitle'] ?? data['sender']?['title'],
                      'titleAr': data['senderTitleAr'] ?? data['sender']?['titleAr'],
                    },
                    'createdAt': data['createdAt'],
                  });
                  _scrollToBottom();
                }
              });
              if (data['messageId'] != null) {
                ref
                    .read(sharedChatRepositoryProvider)
                    .markAsRead(widget.conversationId, [data['messageId'].toString()]);
              }
            }
          }
        });

    _readSubscription = ref
        .read(socketServiceProvider)
        .onEvent(SocketEvent.chatRead)
        .listen((data) {
          if (mounted && data['conversationId'] == widget.conversationId) {
            final lastReadAtStr = data['lastReadAt'];
            final lastReadAt = lastReadAtStr != null
                ? DateTime.tryParse(lastReadAtStr.toString())
                : null;
            final readerUserId = data['userId']?.toString();
            if (readerUserId != _currentUserId) {
              setState(() {
                for (var m in _messages) {
                  final sender = m['sender'] as Map?;
                  if (sender?['id']?.toString() == _currentUserId?.toString()) {
                    if (lastReadAt != null) {
                      final created = DateTime.tryParse(m['createdAt']?.toString() ?? '');
                      if (created != null && !created.isAfter(lastReadAt)) {
                        m['isRead'] = true;
                      }
                    }
                  }
                }
              });
            }
          }
        });

    _closedSubscription?.cancel();
    _closedSubscription = ref
        .read(socketServiceProvider)
        .onEvent(SocketEvent.conversationClosed)
        .listen((data) {
          if (mounted &&
              data is Map &&
              data['conversationId']?.toString() == widget.conversationId) {
            setState(() => _isConversationClosed = true);
          }
        });
  }

  @override
  void dispose() {
    if (_pushService != null &&
        identical(_pushService!.shouldSuppressForeground, _suppressPredicate)) {
      _pushService!.shouldSuppressForeground = null;
    }
    _recordingSubscription?.cancel();
    _recorder?.closeRecorder();
    _recorder = null;
    _messageSubscription?.cancel();
    _readSubscription?.cancel();
    _closedSubscription?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _showAddProductDialog() async {
    if (widget.vendorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.vendorIdNotFound)),
      );
      return;
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddProductInChatDialog(
        vendorId: widget.vendorId!,
        vendorName: widget.vendorName ?? "Vendor",
      ),
    );

    if (result != null) {
      setState(() => _isLoading = true);

      try {
        if (result['isBundleOffer'] == true && result['items'] is List) {
          final rawItems = (result['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (rawItems.isEmpty) {
            setState(() => _isLoading = false);
            return;
          }

          final normalizedItems = <Map<String, dynamic>>[];
          String? firstImageUrl;

          for (final entry in rawItems) {
            String? itemImageUrl = entry['imageUrl']?.toString();
            if (entry['imageFile'] is XFile) {
              final xFile = entry['imageFile'] as XFile;
              if (!await _validateMediaSize(xFile.path)) {
                setState(() => _isLoading = false);
                return;
              }
              final uploadRes = await ref
                  .read(sharedChatRepositoryProvider)
                  .uploadMedia(widget.conversationId, xFile.path);
              itemImageUrl = _extractMediaUrl(uploadRes);
            }
            if ((firstImageUrl == null || firstImageUrl.isEmpty) &&
                itemImageUrl != null &&
                itemImageUrl.isNotEmpty) {
              firstImageUrl = itemImageUrl;
            }

            final productId = entry['productId']?.toString().trim();
            final variantId = entry['variantId']?.toString().trim();
            final priceInt = (entry['price'] as num?)?.round() ?? 0;
            final qtyInt = (entry['quantity'] as num?)?.round() ?? 1;
            final name = entry['name']?.toString().trim() ?? 'إجمالي الطلب';
            final nameAr =
                entry['nameAr']?.toString().trim().isNotEmpty == true
                    ? entry['nameAr'].toString().trim()
                    : name;

            normalizedItems.add({
              if (productId != null && productId.isNotEmpty) ...{
                'id': productId,
                'productId': productId,
              },
              if (variantId != null && variantId.isNotEmpty) ...{
                'variantId': variantId,
                if (entry['variantName'] != null)
                  'variantName': entry['variantName'],
                if (entry['variantNameAr'] != null)
                  'variantNameAr': entry['variantNameAr'],
              },
              if (entry['optionIds'] is List &&
                  (entry['optionIds'] as List).isNotEmpty)
                'optionIds': List<String>.from(entry['optionIds'] as List),
              if (entry['options'] is List &&
                  (entry['options'] as List).isNotEmpty)
                'options': entry['options'],
              'selectedUnit': entry['selectedUnit']?.toString() ?? 'package',
              'name': name,
              'nameAr': nameAr,
              'price': priceInt,
              'quantity': qtyInt,
              'maxQuantity': qtyInt,
              if (entry['isCustomTotal'] == true) 'isCustomTotal': true,
              if (entry['description'] != null &&
                  entry['description'].toString().trim().isNotEmpty) ...{
                'description': entry['description'].toString().trim(),
                'descriptionAr': entry['description'].toString().trim(),
              },
              if (itemImageUrl != null && itemImageUrl.isNotEmpty) ...{
                'image': itemImageUrl,
                'imageUrl': itemImageUrl,
              },
            });
          }

          final totalPriceInt = (result['totalPrice'] as num?)?.round() ?? 0;
          final notes = result['notes']?.toString().trim() ?? '';
          final isMultiItem = normalizedItems.length > 1;
          final single = normalizedItems.first;
          final isSingleCustom =
              !isMultiItem && single['isCustomTotal'] == true;

          final Map<String, dynamic> summaryProduct = isMultiItem
              ? {
                  'name': '${normalizedItems.length} items offer',
                  'nameAr': 'عرض ${normalizedItems.length} أصناف',
                  'price': totalPriceInt,
                  'maxQuantity': 1,
                  if (notes.isNotEmpty) ...{
                    'description': notes,
                    'descriptionAr': notes,
                  },
                  if (firstImageUrl != null && firstImageUrl.isNotEmpty) ...{
                    'image': firstImageUrl,
                    'imageUrl': firstImageUrl,
                  },
                }
              : {
                  ...single,
                  'price': totalPriceInt,
                  if (notes.isNotEmpty &&
                      (single['description']?.toString().isEmpty ?? true)) ...{
                    'description': notes,
                    'descriptionAr': notes,
                  },
                };

          final metadata = {
            'type': 'OFFER',
            'isMultiItem': isMultiItem,
            if (isSingleCustom) 'isCustomTotal': true,
            'totalPrice': totalPriceInt,
            if (notes.isNotEmpty) 'notes': notes,
            'items': normalizedItems,
            'product': summaryProduct,
            'vendorId': widget.vendorId,
            if (widget.vendorName != null &&
                widget.vendorName!.trim().isNotEmpty)
              'vendorName': widget.vendorName!.trim(),
          };

          final text = isMultiItem
              ? 'عرض طلب (${normalizedItems.length} أصناف) - $totalPriceInt ج.م'
              : (isSingleCustom
                  ? 'إجمالي الطلب - $totalPriceInt ج.م'
                  : 'Offer: ${single['name']} - $totalPriceInt EGP');

          await ref.read(sharedChatRepositoryProvider).sendMessage(
                widget.conversationId,
                text,
                type: 'PRODUCT',
                metadata: metadata,
              );

          _loadMessages();
          return;
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorUtils.translate(context, e))),
        );
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _escalateTicket() async {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final l10n = AppLocalizations.of(context)!;
    final confirm = await AppConfirmDialog.show(
      context,
      title: l10n.escalateComplaint,
      message: l10n.escalateComplaintConfirm,
      cancelLabel: l10n.cancel,
      confirmLabel: isAr ? 'تأكيد التصعيد' : 'Confirm Escalation',
      icon: LucideIcons.arrowUpRight,
      accentColor: const Color(0xFFD97706),
      confirmBackgroundColor: const Color(0xFFD97706),
      confirmForegroundColor: Colors.white,
      confirmIcon: LucideIcons.arrowUpRight,
    );

    if (confirm != true) return;

    if (!mounted) return;

    _showProgressDialog(isAr ? 'جاري تصعيد الشكوى...' : 'Escalating ticket...');

    try {
      // 1. Fetch active ticket details
      final activeTicket = await _resolveActiveTicket();
      final ticketRepo = ref.read(sharedSupportTicketsRepositoryProvider);

      if (activeTicket == null) {
        if (mounted) {
          Navigator.pop(context); // Close loading
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isAr
                    ? 'خطأ: لم يتم العثور على التذكرة النشطة!'
                    : 'Error: Active ticket not found!',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final ticketId = activeTicket['id'].toString();

      // Update status on backend to ESCALATED
      await ticketRepo.ticketsUpdate(
        id: ticketId,
        updateTicketDto: UpdateTicketDto((b) => b..status = UpdateTicketDtoStatusEnum.ESCALATED),
      );

      _loadMessages();

      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'تم تصعيد الشكوى للإدارة بنجاح!'
                  : 'Complaint escalated successfully!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorUtils.translate(context, e)), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showProgressDialog(String message) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AppDialog(
        maxWidth: 300,
        canPop: false,
        showDividers: false,
        bodyPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        body: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                message,
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _transferTicket() async {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    // 1. Fetch active ticket to get the ticket ID
    setState(() => _isLoading = true);
    Map<String, dynamic>? activeTicket;
    try {
      activeTicket = await _resolveActiveTicket();
    } catch (e) {
      debugPrint('Error fetching ticket: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }

    if (activeTicket == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'لم يتم العثور على التذكرة النشطة لهذه المحادثة!'
                  : 'Active ticket not found for this conversation!',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final ticketId = activeTicket['id'].toString();
    if (!mounted) return;

    // 2. Show Category Selection Dialog
    final categories = [
      (
        'DELIVERY',
        isAr ? 'التوصيل ومسؤولو السائقين' : 'Delivery',
        LucideIcons.truck,
        AppColors.info,
      ),
      (
        'VENDOR',
        isAr ? 'المطاعم والشركاء' : 'Vendors',
        LucideIcons.store,
        AppColors.primary,
      ),
      (
        'PAYMENT',
        isAr ? 'الدفع والحسابات' : 'Payment',
        LucideIcons.creditCard,
        Colors.teal,
      ),
      (
        'ACCOUNT',
        isAr ? 'إدارة الحساب' : 'Account',
        LucideIcons.userCheck,
        const Color(0xFFD97706),
      ),
      (
        'RETURN_COMPLAINT',
        isAr ? 'المرتجعات والشكاوى' : 'Return / Complaint',
        LucideIcons.rotateCcw,
        Colors.purple,
      ),
      (
        'OTHER',
        isAr ? 'أخرى' : 'Other',
        LucideIcons.helpCircle,
        AppColors.textSecondary,
      ),
    ];

    final selectedCategory = await showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        maxWidth: 460,
        header: AppDialogHeader(
          icon: LucideIcons.arrowRightLeft,
          title: isAr ? 'تحويل الشكوى إلى' : 'Transfer Ticket To',
          subtitle: isAr
              ? 'اختر القسم المختص لتحويل هذه المحادثة إليه'
              : 'Select the department to transfer this conversation to',
          onClose: () => Navigator.pop(ctx),
        ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < categories.length; i++) ...[
              InkWell(
                onTap: () => Navigator.pop(ctx, categories[i].$1),
                borderRadius: BorderRadius.circular(12),
                child: AppDialogSectionCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: categories[i].$4.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          categories[i].$3,
                          size: 18,
                          color: categories[i].$4,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          categories[i].$2,
                          style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Icon(
                        isAr
                            ? LucideIcons.chevronLeft
                            : LucideIcons.chevronRight,
                        size: 16,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (i != categories.length - 1) const SizedBox(height: 8),
            ],
          ],
        ),
        footer: AppDialogFooter(
          cancelLabel: isAr ? 'إلغاء' : 'Cancel',
          onCancel: () => Navigator.pop(ctx),
        ),
      ),
    );

    if (selectedCategory == null) return;

    if (!mounted) return;

    // 3. Confirm Transfer Dialog
    final confirm = await AppConfirmDialog.show(
      context,
      title: isAr ? 'تأكيد التحويل' : 'Confirm Transfer',
      message: isAr
          ? 'هل أنت متأكد من تحويل هذه الشكوى؟ سيتم إلغاء تعيينك وخروجك من المحادثة.'
          : 'Are you sure you want to transfer this ticket? You will be unassigned and kicked from this conversation.',
      cancelLabel: isAr ? 'إلغاء' : 'Cancel',
      confirmLabel: isAr ? 'تأكيد' : 'Confirm',
      icon: LucideIcons.arrowRightLeft,
      confirmIcon: LucideIcons.check,
    );

    if (confirm != true) return;

    if (!mounted) return;

    // 4. Perform Transfer API Call
    _showProgressDialog(
      isAr ? 'جاري تحويل الشكوى...' : 'Transferring ticket...',
    );

    try {
      final ticketRepo = ref.read(sharedSupportTicketsRepositoryProvider);

      // Perform PATCH update on backend
      final success = await ticketRepo.ticketsUpdate(
        id: ticketId,
        updateTicketDto: UpdateTicketDto((b) {
          switch (selectedCategory) {
            case 'DELIVERY': b.category = UpdateTicketDtoCategoryEnum.DELIVERY; break;
            case 'VENDOR': b.category = UpdateTicketDtoCategoryEnum.VENDOR; break;
            case 'PAYMENT': b.category = UpdateTicketDtoCategoryEnum.PAYMENT; break;
            case 'ACCOUNT': b.category = UpdateTicketDtoCategoryEnum.ACCOUNT; break;
            case 'RETURN_COMPLAINT': b.category = UpdateTicketDtoCategoryEnum.RETURN_COMPLAINT; break;
            case 'OTHER': b.category = UpdateTicketDtoCategoryEnum.OTHER; break;
          }
        }),
      );

      if (success != null) {
        if (mounted) {
          Navigator.pop(context); // Close loading dialog
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isAr
                    ? 'تم تحويل الشكوى بنجاح!'
                    : 'Ticket transferred successfully!',
              ),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context); // Kick and go back to ticket list!
        }
      } else {
        throw Exception('ticket.error.category_update_failed');
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorUtils.translate(context, e)), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _changeTicketStatus() async {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    // 1. Fetch active ticket to get the ticket ID and current status
    setState(() => _isLoading = true);
    Map<String, dynamic>? activeTicket;
    try {
      activeTicket = await _resolveActiveTicket(forceRefresh: true);
    } catch (e) {
      debugPrint('Error fetching ticket: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }

    if (activeTicket == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'لم يتم العثور على التذكرة النشطة لهذه المحادثة!'
                  : 'Active ticket not found for this conversation!',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final ticketId = activeTicket['id'].toString();
    final currentStatus = activeTicket['status']?.toString() ?? 'OPEN';
    if (!mounted) return;

    // 2. Show Status Selection Dialog
    final selectedStatus = await showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        maxWidth: 440,
        header: AppDialogHeader(
          icon: LucideIcons.tag,
          title: isAr ? 'تغيير حالة الشكوى' : 'Change Ticket Status',
          subtitle: isAr
              ? 'اختر الحالة الجديدة لهذه الشكوى'
              : 'Select the updated status for this ticket',
          onClose: () => Navigator.pop(ctx),
        ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildStatusTile(
              ctx,
              'OPEN',
              isAr ? 'مفتوح' : 'Open',
              currentStatus,
              AppColors.info,
            ),
            const SizedBox(height: 8),
            _buildStatusTile(
              ctx,
              'IN_PROGRESS',
              isAr ? 'قيد المعالجة' : 'In Progress',
              currentStatus,
              const Color(0xFFD97706),
            ),
            const SizedBox(height: 8),
            _buildStatusTile(
              ctx,
              'WAITING_ON_USER',
              isAr ? 'بانتظار العميل' : 'Waiting on User',
              currentStatus,
              Colors.purple,
            ),
            const SizedBox(height: 8),
            _buildStatusTile(
              ctx,
              'ESCALATED',
              isAr ? 'تم التصعيد' : 'Escalated',
              currentStatus,
              const Color(0xFFD97706),
            ),
            const SizedBox(height: 8),
            _buildStatusTile(
              ctx,
              'RESOLVED',
              isAr ? 'تم الحل' : 'Resolved',
              currentStatus,
              AppColors.success,
            ),
            const SizedBox(height: 8),
            _buildStatusTile(
              ctx,
              'CLOSED',
              isAr ? 'مغلق' : 'Closed',
              currentStatus,
              AppColors.textSecondary,
            ),
          ],
        ),
        footer: AppDialogFooter(
          cancelLabel: isAr ? 'إلغاء' : 'Cancel',
          onCancel: () => Navigator.pop(ctx),
        ),
      ),
    );

    if (selectedStatus == null || selectedStatus == currentStatus) return;

    if (!mounted) return;

    // 3. Perform Status Change API Call
    _showProgressDialog(
      isAr ? 'جاري تحديث الحالة...' : 'Updating ticket status...',
    );

    try {
      final ticketRepo = ref.read(sharedSupportTicketsRepositoryProvider);
      final success = await ticketRepo.ticketsUpdate(
        id: ticketId,
        updateTicketDto: UpdateTicketDto((b) {
          switch (selectedStatus) {
            case 'OPEN': b.status = UpdateTicketDtoStatusEnum.OPEN; break;
            case 'IN_PROGRESS': b.status = UpdateTicketDtoStatusEnum.IN_PROGRESS; break;
            case 'WAITING_ON_USER': b.status = UpdateTicketDtoStatusEnum.WAITING_ON_USER; break;
            case 'ESCALATED': b.status = UpdateTicketDtoStatusEnum.ESCALATED; break;
            case 'RESOLVED': b.status = UpdateTicketDtoStatusEnum.RESOLVED; break;
            case 'CLOSED': b.status = UpdateTicketDtoStatusEnum.CLOSED; break;
          }
        }),
      );

      if (success != null) {
        if (mounted) {
          Navigator.pop(context); // Close loading dialog
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isAr
                    ? 'تم تحديث حالة الشكوى بنجاح!'
                    : 'Ticket status updated successfully!',
              ),
              backgroundColor: Colors.green,
            ),
          );
          _loadMessages();
        }
      } else {
        throw Exception('ticket.error.status_update_failed');
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorUtils.translate(context, e)), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildStatusTile(
    BuildContext ctx,
    String value,
    String label,
    String currentStatus,
    Color color,
  ) {
    final theme = Theme.of(ctx);
    final isSelected = currentStatus == value;
    return InkWell(
      onTap: () => Navigator.pop(ctx, value),
      borderRadius: BorderRadius.circular(12),
      child: AppDialogSectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        backgroundColor: isSelected
            ? color.withValues(alpha: 0.1)
            : AppDialogStyles.sectionCardColor(ctx),
        borderColor: isSelected
            ? color.withValues(alpha: 0.45)
            : AppDialogStyles.borderColor(ctx),
        child: Row(
          children: [
            Icon(
              isSelected ? LucideIcons.checkCircle : LucideIcons.circle,
              size: 18,
              color: isSelected ? color : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? color : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _resolveActiveTicket({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _activeTicket != null && _activeTicket!['id'] != null) {
      return _activeTicket;
    }

    // 1. Check inline supportTicket / ticketId from inbox conversations
    final inboxItems = ref.read(sharedInboxProvider).conversations;
    for (final item in inboxItems) {
      if (item['id']?.toString() == widget.conversationId) {
        final st = item['supportTicket'];
        if (st is Map && st['id'] != null) {
          final resolved = <String, dynamic>{
            ...Map<String, dynamic>.from(st),
            'conversationId': widget.conversationId,
            'orderId': st['orderId'] ?? item['orderId'],
            'order': st['order'] ?? item['order'],
          };
          _activeTicket = resolved;
          return resolved;
        }
        final inlineTicketId = item['ticketId']?.toString();
        if (inlineTicketId != null && inlineTicketId.isNotEmpty) {
          final resolved = <String, dynamic>{
            'id': inlineTicketId,
            'conversationId': widget.conversationId,
            'status': item['ticketStatus'] ?? 'OPEN',
            'category': item['ticketCategory'],
            'subCategory': item['ticketSubCategory'],
            'orderId': item['orderId'],
            'order': item['order'],
          };
          _activeTicket = resolved;
          return resolved;
        }
      }
    }

    // 2. Fallback to support tickets repository
    final ticketRepo = ref.read(sharedSupportTicketsRepositoryProvider);
    final result = await ticketRepo.getTickets(limit: 50);
    final tickets = result['tickets'] as List? ?? [];
    final active = tickets.firstWhere(
      (t) => t is Map && t['conversationId'] == widget.conversationId,
      orElse: () => null,
    );
    if (active is Map) {
      _activeTicket = Map<String, dynamic>.from(active);
      return _activeTicket;
    }
    return _activeTicket;
  }

  Future<void> _loadTicketAndOrderDetails() async {
    if (widget.type != 'SUPPORT') return;

    try {
      final active = await _resolveActiveTicket();

      if (active != null) {
        final orderId = active['order']?['id'] ?? active['orderId'];
        if (orderId != null) {
          final ordersRepo = ref.read(adminOrdersRepositoryProvider);
          final details = await ordersRepo.getOrderById(orderId.toString());
          if (details != null && mounted) {
            setState(() {
              _orderDetails = details;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading ticket/order details: $e');
    }
  }

  Widget _buildOrderBanner() {
    if (widget.type != 'SUPPORT' || _orderDetails == null) {
      return const SizedBox();
    }

    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final orderType = OrderTypeHelper.resolve(_orderDetails);
    final orderNum = _orderDetails!['orderNumber'] ?? 'N/A';
    final status = _orderDetails!['status']?.toString() ?? 'PENDING';
    final total =
        (_orderDetails!['grandTotal'] ??
                _orderDetails!['totalFee'] ??
                _orderDetails!['total'] ??
                '0')
            .toString();
    final payment = _orderDetails!['paymentMethod']?.toString() ?? 'CASH';
    final pickupAddress = _orderDetails!['pickupAddress']?.toString().trim() ?? '';
    final address = _orderDetails!['deliveryAddress']?.toString() ?? '';
    final itemDetails = _orderDetails!['itemDetails']?.toString().trim() ?? '';
    final requestedVehicle = _orderDetails!['requestedVehicleType']?.toString() ?? '';
    final customer = _orderDetails!['customer']?['user'] ?? {};
    final customerName = customer['name'] ?? '';
    final customerPhone = customer['phone'] ?? '';
    final customerAvatar = customer['avatar']?.toString();
    final driver = _orderDetails!['driver'] ?? {};
    final driverUser = driver['user'] ?? {};
    final driverName =
        driver['name']?.toString() ?? driverUser['name']?.toString() ?? '';
    final driverPhone = driverUser['phone']?.toString() ?? '';
    final driverAvatar =
        driver['avatar']?.toString() ?? driverUser['avatar']?.toString();
    final vendor = _orderDetails!['vendor'] ?? {};
    final vendorName = vendor['storeName']?.toString().trim() ?? '';
    final vendorLogo = orderType.isStandard ? vendor['logo']?.toString() : null;
    final items = orderType.isStandard
        ? (_orderDetails!['items'] as List? ?? [])
        : const <dynamic>[];

    Color statusColor;
    switch (status.toUpperCase()) {
      case 'PENDING':
        statusColor = Colors.orange;
        break;
      case 'ACCEPTED':
        statusColor = Colors.blue;
        break;
      case 'PREPARING':
        statusColor = Colors.indigo;
        break;
      case 'READY_FOR_PICKUP':
        statusColor = Colors.purple;
        break;
      case 'DRIVER_ASSIGNED':
        statusColor = Colors.teal;
        break;
      case 'PICKED_UP':
        statusColor = Colors.cyan;
        break;
      case 'DELIVERED':
        statusColor = Colors.green;
        break;
      case 'CANCELLED':
        statusColor = Colors.red;
        break;
      default:
        statusColor = Colors.grey;
    }
    final statusText = OrderTypeHelper.customerStatusLabel(
      orderType,
      status,
      isArabic: isAr,
    );
    final subtitleSecondary = orderType.isNonStandard
        ? (requestedVehicle.isNotEmpty
            ? VehicleTypeHelper.label(requestedVehicle, isArabic: isAr)
            : '')
        : vendorName;
    final subtitleText = subtitleSecondary.isNotEmpty
        ? '$total ${isAr ? 'ج.م' : 'EGP'} • $subtitleSecondary'
        : '$total ${isAr ? 'ج.م' : 'EGP'}';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: (Theme.of(context).brightness == Brightness.dark ? AppColors.surfaceDark : AppColors.surface).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Toggle Bar
            InkWell(
              onTap: () {
                setState(() {
                  _isOrderExpanded = !_isOrderExpanded;
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    AppNetworkAvatar(
                      imageUrl: ImageUtils.formatImageUrl(vendorLogo),
                      size: 36,
                      borderRadius: 10,
                      fallbackIcon: orderType.isNonStandard
                          ? VehicleTypeHelper.icon(
                              requestedVehicle.isNotEmpty
                                  ? requestedVehicle
                                  : (orderType.isRide ? 'CAR' : 'MOTORCYCLE'),
                            )
                          : LucideIcons.shoppingBag,
                      fallbackIconSize: 18,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                      foregroundColor: AppColors.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${OrderTypeHelper.requestTypeLabel(orderType, isArabic: isAr)} #$orderNum',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.3),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      _isOrderExpanded
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),

            // Expanded content
            if (_isOrderExpanded) ...[
              Container(height: 1, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Delivery Details
                    if (driverName.isNotEmpty ||
                        driverPhone.isNotEmpty) ...[
                      Row(
                        children: [
                          AppNetworkAvatar(
                            imageUrl: ImageUtils.formatImageUrl(driverAvatar),
                            size: 24,
                            fallbackIcon: LucideIcons.bike,
                            fallbackIconSize: 13,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              driverName.isNotEmpty
                                  ? driverName
                                  : (isAr ? 'السائق' : 'Driver'),
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (driverPhone.isNotEmpty)
                            InkWell(
                              onTap: () => ExternalActionLauncher.callPhone(
                                driverPhone,
                                context: context,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  LucideIcons.phone,
                                  size: 14,
                                  color: Colors.green,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (customerName.isNotEmpty ||
                        customerPhone.isNotEmpty) ...[
                      Row(
                        children: [
                          AppNetworkAvatar(
                            imageUrl: ImageUtils.formatImageUrl(customerAvatar),
                            size: 24,
                            fallbackIcon: LucideIcons.user,
                            fallbackIconSize: 13,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              customerName,
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (customerPhone.isNotEmpty)
                            InkWell(
                              onTap: () => ExternalActionLauncher.callPhone(
                                customerPhone,
                                context: context,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  LucideIcons.phone,
                                  size: 14,
                                  color: Colors.green,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (orderType.isNonStandard && pickupAddress.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            LucideIcons.circleDot,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${OrderTypeHelper.pickupLabel(orderType, isArabic: isAr)}: $pickupAddress',
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (address.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            LucideIcons.mapPin,
                            size: 14,
                            color: Colors.redAccent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              orderType.isNonStandard
                                  ? '${OrderTypeHelper.dropoffLabel(orderType, isArabic: isAr)}: $address'
                                  : address,
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.creditCard,
                          size: 14,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${isAr ? 'طريقة الدفع:' : 'Payment:'} ${OrderTypeHelper.paymentMethodLabel(orderType, payment, isArabic: isAr)}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),

                    if (orderType.isCustomDelivery && itemDetails.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        isAr ? 'تفاصيل الشحنة:' : 'Package Details:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        itemDetails,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],

                    if (orderType.isStandard && items.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        isAr ? 'المنتجات المطلوبة:' : 'Items Ordered:',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Products List
                      ...items.map((item) {
                      final productName = item['product']?['name'] ?? item['productName'] ?? '';
                      final variantName = item['variantName'] ?? '';
                      final quantity = item['quantity'] ?? 1;
                      final itemPrice = item['unitPrice'] ?? '0';
                      final selectedOpts =
                          item['selectedOptions'] as List? ?? [];

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.02),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$quantity x $productName${variantName.isNotEmpty ? ' ($variantName)' : ''}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$itemPrice ${isAr ? 'ج.م' : 'EGP'}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                            if (selectedOpts.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              ...selectedOpts.map(
                                (opt) => Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 12,
                                    top: 2,
                                  ),
                                  child: Text(
                                    '+ ${opt['optionName']} (+${opt['priceAdded']} ${isAr ? 'ج.م' : 'EGP'})',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context).colorScheme.onSurface.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<bool> _validateMediaSize(String path) async {
    final file = File(path);
    if (!await file.exists()) return false;
    final size = await file.length();
    final config = ref.read(mediaConfigServiceProvider);
    if (!config.validateFileSize(size, 'CHAT')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.fileExceedsMaxSize(MediaConfigService.chatMediaLimitMB.toString())),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _pickDocument() async {
    final option = await ChatMediaPickerSheet.show(context, allowVideo: true);
    if (option == null || !mounted) return;

    final picker = ImagePicker();
    XFile? pickedFile;
    bool isVideo = false;

    try {
      switch (option) {
        case ChatMediaPickerOption.cameraPhoto:
          pickedFile = await picker.pickImage(
            source: ImageSource.camera,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 85,
          );
          break;
        case ChatMediaPickerOption.galleryPhoto:
          pickedFile = await picker.pickImage(
            source: ImageSource.gallery,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 85,
          );
          break;
        case ChatMediaPickerOption.cameraVideo:
          pickedFile = await picker.pickVideo(
            source: ImageSource.camera,
            maxDuration: const Duration(minutes: 2),
          );
          isVideo = true;
          break;
        case ChatMediaPickerOption.galleryVideo:
          pickedFile = await picker.pickVideo(
            source: ImageSource.gallery,
            maxDuration: const Duration(minutes: 5),
          );
          isVideo = true;
          break;
        case ChatMediaPickerOption.location:
          return;
      }
    } catch (e) {
      MediaPermissionHelper.handlePickerError(
        e,
        context: mounted ? context : null,
      );
      return;
    }

    if (pickedFile == null || !mounted) return;

    final path = pickedFile.path;
    if (!await _validateMediaSize(path) || !mounted) return;

    final caption = await ChatMediaCaptionDialog.show(
      context,
      filePath: path,
      isVideo: isVideo,
    );
    if (caption == null || !mounted) return;

    final msgType = isVideo ? 'VIDEO' : 'IMAGE';
    final tempId = 'temp-${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _messages.insert(0, {
        'id': tempId,
        'text': caption,
        'type': msgType,
        'mediaUrl': null,
        'isUploading': true,
        'localFilePath': path,
        'uploadProgress': 0.05,
        'sender': {
          'id': _currentUserId,
          'role': _currentUserRole ?? 'VENDOR_MEMBER',
          'name': 'Me',
        },
        'createdAt': DateTime.now().toIso8601String(),
      });
    });
    _scrollToBottom();

    try {
      final repository = ref.read(sharedChatRepositoryProvider);
      int lastUpdate = 0;
      final uploadRes = await repository.uploadMedia(
        widget.conversationId,
        path,
        onSendProgress: (sent, total) {
          if (total <= 0 || !mounted) return;
          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - lastUpdate > 80 || sent >= total) {
            lastUpdate = now;
            setState(() {
              final idx = _messages.indexWhere((m) => m['id'] == tempId);
              if (idx != -1) {
                _messages[idx]['uploadProgress'] = (sent / total).clamp(0.05, 0.98);
              }
            });
          }
        },
      );
      final mediaUrl = _extractMediaUrl(uploadRes);

      if (mediaUrl != null) {
        setState(() {
          final idx = _messages.indexWhere((m) => m['id'] == tempId);
          if (idx != -1) {
            _messages[idx]['mediaUrl'] = mediaUrl;
            _messages[idx]['isUploading'] = false;
          }
        });

        await repository.sendMessage(
          widget.conversationId,
          caption,
          type: msgType,
          mediaUrl: mediaUrl,
        );
        _loadMessages();
      } else {
        setState(() {
          _messages.removeWhere((m) => m['id'] == tempId);
        });
      }
    } catch (_) {
      setState(() {
        _messages.removeWhere((m) => m['id'] == tempId);
      });
    }
  }

  Future<void> _startRecording() async {
    final ready = await _ensureRecorderInitialized();
    if (!ready || !mounted) return;
    await VoiceAudioHelper.configureForRecording();
    final tempDir = await getTemporaryDirectory();
    _recordingPath = VoiceAudioHelper.buildRecordingPath(tempDir.path);
    await _recorder!.startRecorder(
      toFile: _recordingPath,
      codec: VoiceAudioHelper.recordingCodec,
    );
    _recordingSubscription = _recorder!.onProgress!.listen((e) {
      if (mounted) {
        setState(() {
          _recordingDuration = e.duration;
        });
        if (e.decibels != null) {
          final db = e.decibels!;
          final double normalized = db < 0
              ? ((db + 60.0) / 60.0).clamp(0.12, 1.0)
              : (db / 90.0).clamp(0.12, 1.0);
          _waveformSamples.add(((normalized * 100).round()) / 100.0);
        }
      }
    });
    setState(() {
      _isRecording = true;
      _recordingDuration = Duration.zero;
      _waveformSamples.clear();
    });
  }

  Future<void> _cancelRecording() async {
    if (!_isRecording) return;
    await _recorder!.stopRecorder();
    _recordingSubscription?.cancel();

    if (_recordingPath != null) {
      final file = File(_recordingPath!);
      if (await file.exists()) {
        await file.delete();
      }
    }

    setState(() {
      _isRecording = false;
      _recordingDuration = Duration.zero;
    });
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;
    await _recorder!.stopRecorder();
    _recordingSubscription?.cancel();

    final duration = _recordingDuration;

    setState(() {
      _isRecording = false;
      _recordingDuration = Duration.zero;
    });

    if (_recordingPath != null) {
      final file = File(_recordingPath!);
      if (await file.exists()) {
        final size = await file.length();
        if (size < 100 || duration.inMilliseconds < 800) {
          await file.delete();
          return;
        }
      }
      
      if (!await _validateMediaSize(_recordingPath!)) return;

      final tempId = 'temp-${DateTime.now().millisecondsSinceEpoch}';
      setState(() {
        _messages.insert(0, {
          'id': tempId,
          'text': '',
          'type': 'AUDIO',
          'mediaUrl': null,
          'isUploading': true,
          'sender': {
            'id': _currentUserId,
            'role': 'VENDOR_MEMBER',
            'name': 'Me',
          },
          'createdAt': DateTime.now().toIso8601String(),
        });
      });
      _scrollToBottom();

      final repository = ref.read(sharedChatRepositoryProvider);
      final uploadRes = await repository.uploadMedia(
        widget.conversationId,
        _recordingPath!,
      );
      final mediaUrl = _extractMediaUrl(uploadRes);

      if (mediaUrl != null) {
        setState(() {
          final idx = _messages.indexWhere((m) => m['id'] == tempId);
          if (idx != -1) {
            _messages[idx]['mediaUrl'] = mediaUrl;
            _messages[idx]['isUploading'] = false;
          }
        });

        final metadata = {
          'durationMs': duration.inMilliseconds,
          if (_waveformSamples.isNotEmpty)
            'waveform': List<double>.from(_waveformSamples),
        };

        await repository.sendMessage(
          widget.conversationId,
          '',
          type: 'AUDIO',
          mediaUrl: mediaUrl,
          metadata: metadata,
        );
        _loadMessages();
      } else {
        setState(() {
          _messages.removeWhere((m) => m['id'] == tempId);
        });
      }
    }
  }

  String? _extractMediaUrl(dynamic responseData) {
    if (responseData is Map) {
      if (responseData['data'] != null && responseData['data'] is Map && responseData['data']['url'] != null) {
        return responseData['data']['url'];
      } else if (responseData['url'] != null) {
        return responseData['url'];
      }
    }
    return null;
  }

  Future<void> _loadMessages() async {
    try {
      final repository = ref.read(sharedChatRepositoryProvider);
      final response = await repository.getMessages(widget.conversationId);
      
      List<dynamic> data = [];
      if (response is Map) {
        if (response.containsKey('hasMore')) _hasMore = response['hasMore'] == true;
        if (response.containsKey('nextCursor')) _nextCursor = response['nextCursor'];
      }
      
      if (response is List) {
        data = response;
      } else if (response is Map && response.containsKey('messages')) {
        data = response['messages'];
      } else if (response is Map && response.containsKey('data')) {
        final resData = response['data'];
        if (resData is Map && resData.containsKey('messages')) {
          data = resData['messages'];
        } else if (resData is List) {
          data = resData;
        }
      }

      if (mounted) {
        setState(() {
          // Remove optimistic/temp messages before merging real ones
          _messages.removeWhere(
            (m) => m['id']?.toString().startsWith('temp-') ?? false,
          );

          final fetchedMessages = data.map((m) {
            return Map<String, dynamic>.from(m as Map);
          }).toList().reversed.toList();

          // Merge with existing messages (avoid duplicates from socket)
          for (var msg in fetchedMessages) {
            if (!_messages.any(
              (m) => m['id']?.toString() == msg['id']?.toString(),
            )) {
              _messages.add(msg);
            }
          }

          // Sort by date newest first
          _messages.sort(
            (a, b) => DateTime.parse(
              b['createdAt'],
            ).compareTo(DateTime.parse(a['createdAt'])),
          );

          _isLoading = false;
        });
        _scrollToBottom();
        final validMessages = _messages.where((m) => 
          m['id'] != null && 
          !m['id'].toString().startsWith('temp-') && 
          !m['id'].toString().startsWith('upload-')
        ).toList();
        if (validMessages.isNotEmpty) {
          repository.markAsRead(widget.conversationId, [validMessages.first['id'].toString()]);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
          ),
        );
      }
    }
  }

  Future<void> _loadMoreMessages() async {
    if (!_hasMore || _isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final repository = ref.read(sharedChatRepositoryProvider);
      final response = await repository.getMessages(
        widget.conversationId,
        before: _nextCursor,
      );

      List<dynamic> data = [];
      if (response is Map) {
        if (response.containsKey('hasMore')) _hasMore = response['hasMore'] == true;
        if (response.containsKey('nextCursor')) _nextCursor = response['nextCursor'];
      }
      
      if (response is List) {
        data = response;
      } else if (response is Map && response.containsKey('messages')) {
        data = response['messages'];
      } else if (response is Map && response.containsKey('data')) {
        final resData = response['data'];
        if (resData is Map && resData.containsKey('messages')) {
          data = resData['messages'];
        } else if (resData is List) {
          data = resData;
        }
      }

      if (mounted && data.isNotEmpty) {
        setState(() {
          final fetchedMessages = data.map((m) {
            return Map<String, dynamic>.from(m as Map);
          }).toList().reversed.toList();

          for (var msg in fetchedMessages) {
            if (!_messages.any((m) => m['id']?.toString() == msg['id']?.toString())) {
              _messages.add(msg);
            }
          }
          
          _messages.sort(
            (a, b) => DateTime.parse(b['createdAt']).compareTo(DateTime.parse(a['createdAt'])),
          );
        });
      }
    } catch (e) {
      // Ignore
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final replyId = _replyingTo?['id']?.toString();
    final replyObj = _replyingTo;
    _controller.clear();
    final repository = ref.read(sharedChatRepositoryProvider);

    // Optimistic update
    setState(() {
      _messages.insert(0, {
        'id': 'temp-${DateTime.now().millisecondsSinceEpoch}',
        'text': text,
        'type': 'TEXT',
        'sender': {'id': _currentUserId, 'role': 'VENDOR_MEMBER', 'name': 'Me'},
        'createdAt': DateTime.now().toIso8601String(),
        'replyTo': replyObj,
      });
      _replyingTo = null;
    });
    _scrollToBottom();

    final success = await repository.sendMessage(
      widget.conversationId,
      text,
      replyToId: replyId,
    );
    if (success != null) {
      _loadMessages();
    }
  }

  
  Widget _buildQuickSwitcherDrawer() {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: const Text('Quick Switch', style: TextStyle(fontWeight: FontWeight.bold)),
              leading: const Icon(LucideIcons.arrowRightLeft),
            ),
            const Divider(),
            Expanded(
              child: Consumer(
                builder: (context, ref, child) {
                  final state = ref.watch(sharedInboxProvider);
                  if (state.isLoading && state.conversations.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  
                  final others = state.conversations.where((c) => 
                    c['id'].toString() != widget.conversationId && c['type'] != 'SUPPORT'
                  ).toList();
                  
                  if (others.isEmpty) {
                    return Center(child: Text(AppLocalizations.of(context)?.noDataAvailable ?? 'No other active chats'));
                  }
                  
                  return ListView.builder(
                    itemCount: others.length,
                    itemBuilder: (context, index) {
                      final c = others[index];
                      final List<dynamic> participants = c['participants'] ?? [];
                      Map<String, dynamic>? target = c['user'];
                      if (target == null || target.isEmpty) {
                        if (c['type'] == 'SUPPORT') {
                          final p = participants.where((p) => p['role'] != 'ADMIN' && p['role'] != 'SUPPORT').firstOrNull;
                          if (p != null) target = p as Map<String, dynamic>;
                        } else if (participants.isNotEmpty) {
                          final p = participants.where((p) => p['userId'] != _currentUserId).firstOrNull ?? participants.first;
                          target = p as Map<String, dynamic>;
                        }
                      }
                      
                      final title = target?['name'] ?? c['phoneNumber'] ?? 'User';
                      final avatar = target?['avatar'];
                      final phoneNumber = target?['phone'] ?? target?['phoneNumber'] ?? c['phoneNumber'];
                      
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundImage: avatar != null && avatar.toString().isNotEmpty 
                              ? NetworkImage(ImageUtils.formatImageUrl(avatar.toString())) 
                              : null,
                          child: (avatar == null || avatar.toString().isEmpty) ? const Icon(Icons.person, size: 16) : null,
                        ),
                        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(c['lastMessage']?['text'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          Navigator.pop(context); // close drawer
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AdminChatScreen(
                                conversationId: c['id'].toString(),
                                title: title,
                                avatar: avatar?.toString(),
                                phoneNumber: phoneNumber?.toString(),
                                type: c['type']?.toString(),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      endDrawer: _buildQuickSwitcherDrawer(),
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            AppNetworkAvatar(
              imageUrl: ImageUtils.formatImageUrl(widget.avatar),
              size: 36,
              fallbackIcon: Icons.person,
              fallbackIconSize: 20,
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              foregroundColor: AppColors.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Theme.of(context).brightness == Brightness.dark 
                          ? Colors.white 
                          : AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.vendorName != null)
                    Text(
                      widget.vendorName!,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.primary.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                        letterSpacing:
                            Localizations.localeOf(context).languageCode == 'ar'
                            ? null
                            : 0.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (widget.phoneNumber != null && widget.phoneNumber!.isNotEmpty)
            IconButton(
              icon: const Icon(LucideIcons.phone, size: 20),
              onPressed: () => ExternalActionLauncher.callPhone(
                widget.phoneNumber,
                context: context,
              ),
            ),
          if (widget.type == 'SUPPORT') ...[
            IconButton(
              icon: const Icon(LucideIcons.clipboardCheck, size: 20),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تغيير حالة الشكوى'
                  : 'Change Status',
              onPressed: _changeTicketStatus,
            ),
            IconButton(
              icon: const Icon(LucideIcons.arrowRightLeft, size: 20),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تحويل الشكوى'
                  : 'Transfer Ticket',
              onPressed: _transferTicket,
            ),
            IconButton(
              icon: const Icon(
                LucideIcons.chevronsUp,
                size: 20,
                color: Colors.amber,
              ),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تصعيد عاجل'
                  : 'Escalate',
              onPressed: _escalateTicket,
            ),
          ],
          if (widget.type != 'SUPPORT' &&
              widget.vendorId != null &&
              widget.vendorId!.isNotEmpty &&
              OrderTypeHelper.resolve(_orderDetails).isStandard)
            IconButton(
              icon: const Icon(
                LucideIcons.shoppingBag,
                size: 20,
                color: AppColors.primary,
              ),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'طلب منتج غير موجود بالقائمة / عرض طلب'
                  : 'Unlisted Product / Order Offer',
              onPressed: _showAddProductDialog,
            ),
          Builder(
            builder: (context) => IconButton(
              icon: const Icon(LucideIcons.list, size: 20),
              tooltip: Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تبديل سريع'
                  : 'Quick Switch',
              onPressed: () => Scaffold.of(context).openEndDrawer(),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          image: DecorationImage(
            image: const NetworkImage(
              'https://www.transparenttextures.com/patterns/cubes.png',
            ),
            opacity: 0.03,
            repeat: ImageRepeat.repeat,
            colorFilter: ColorFilter.mode(
              AppColors.primary.withValues(alpha: 0.1),
              BlendMode.srcATop,
            ),
          ),
        ),
        child: Column(
          children: [
            _buildOrderBanner(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : NotificationListener<ScrollNotification>(
                      onNotification: (ScrollNotification scrollInfo) {
                        if (scrollInfo.metrics.pixels >= scrollInfo.metrics.maxScrollExtent - 200) {
                          _loadMoreMessages();
                        }
                        return false;
                      },
                      child: ListView.builder(
                        controller: _scrollController,
                        reverse: true, // Start from bottom
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        itemCount: _messages.length + (_hasMore && _isLoadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _messages.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16.0),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final message = _messages[index];
                          // Use toString() to ensure comparison works even if types differ
                          final isMe =
                              message['sender']['id']?.toString() ==
                              _currentUserId?.toString();
  
                          return GestureDetector(
                            onLongPress: () => _showOptions(message),
                            child: _buildMessageBubble(message, isMe),
                          );
                        },
                      ),
                    ),
            ),
            if (_replyingTo != null)
              ChatReplyBanner(
                senderName: (_replyingTo!['sender']?['name'] ?? _replyingTo!['senderName'] ?? 'Reply').toString(),
                content: (_replyingTo!['text'] ?? '').toString(),
                type: _replyingTo!['type']?.toString(),
                mediaUrl: _replyingTo!['mediaUrl']?.toString(),
                formatImageUrl: ImageUtils.formatImageUrl,
                onCancel: _cancelReply,
              ),
            _buildInput(),
          ],
        ),
      ),
    );
  }

  void _showOptions(dynamic message) {
    if (message['type'] != 'TEXT' &&
        message['type'] != 'IMAGE' &&
        message['type'] != 'AUDIO' &&
        message['type'] != 'FILE') {
      return;
    }

    final isMe =
        message['sender']['id']?.toString() == _currentUserId?.toString();
    final isAdmin = _currentUserRole == 'SUPER_ADMIN';

    final l10n = AppLocalizations.of(context)!;

    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? AppColors.surfaceDark : AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.reply, color: AppColors.primary),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(context);
                _setReplyingTo(message);
              },
            ),
            if ((isAdmin || isMe) && message['type'] == 'TEXT')
              ListTile(
                leading: const Icon(LucideIcons.edit, color: AppColors.primary),
                title: Text(l10n.editMessage),
                onTap: () {
                  Navigator.pop(context);
                  _editMessage(message);
                },
              ),
            ListTile(
              leading: const Icon(LucideIcons.trash2, color: AppColors.error),
              title: Text(
                l10n.deleteMessage,
                style: const TextStyle(color: AppColors.error),
              ),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(message['id']);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(String messageId) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await AppConfirmDialog.show(
      context,
      title: l10n.deleteMessage,
      message: l10n.deleteMessageConfirm,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.delete,
      icon: LucideIcons.trash2,
      confirmIcon: LucideIcons.trash2,
      isDestructive: true,
    );
    if (confirmed == true) {
      await _deleteMessage(messageId);
    }
  }

  Future<void> _deleteMessage(String messageId) async {
    final success = await ref
        .read(sharedChatRepositoryProvider)
        .deleteMessage(widget.conversationId, messageId);
    if (success != null) {
      setState(() {
        _messages.removeWhere((m) => m['id'] == messageId);
      });
    }
  }

  void _editMessage(dynamic message) {
    final l10n = AppLocalizations.of(context)!;
    final editController =
        TextEditingController(text: message['text']?.toString() ?? '');
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AppDialog(
          maxWidth: 480,
          canPop: !isSaving,
          header: AppDialogHeader(
            icon: LucideIcons.edit2,
            title: l10n.editMessage,
            isCloseDisabled: isSaving,
            onClose: () => Navigator.pop(dialogCtx),
          ),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFieldLabel(label: l10n.editMessage, isRequired: true),
              TextField(
                controller: editController,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                style: TextStyle(
                  color: Theme.of(dialogCtx).colorScheme.onSurface,
                  fontSize: 14,
                ),
                decoration: AppDialogStyles.inputDecoration(
                  dialogCtx,
                  hintText: l10n.enterNewText,
                  icon: LucideIcons.messageSquare,
                  isMultiline: true,
                ),
              ),
            ],
          ),
          footer: AppDialogFooter(
            cancelLabel: l10n.cancel,
            onCancel: () => Navigator.pop(dialogCtx),
            confirmLabel: l10n.update,
            confirmIcon: LucideIcons.check,
            isLoading: isSaving,
            onConfirm: isSaving
                ? null
                : () async {
                    final newText = editController.text.trim();
                    if (newText.isNotEmpty && newText != message['text']) {
                      setDialogState(() => isSaving = true);
                      final success = await ref
                          .read(sharedChatRepositoryProvider)
                          .updateMessage(
                            widget.conversationId,
                            message['id'],
                            {'text': newText},
                          );
                      if (success != null && mounted) {
                        setState(() {
                          final index = _messages.indexWhere(
                            (m) => m['id'] == message['id'],
                          );
                          if (index != -1) {
                            _messages[index]['text'] = newText;
                          }
                        });
                      }
                    }
                    if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  },
          ),
        ),
      ),
    ).then((_) => editController.dispose());
  }

  Widget _buildAdminQuotedReply(dynamic replyTo, bool isMe) {
    if (replyTo == null) return const SizedBox.shrink();
    final senderName = replyTo['sender']?['name'] ?? replyTo['senderName'] ?? 'Reply';
    final text = replyTo['text']?.toString();
    final type = replyTo['type']?.toString().toLowerCase();
    final mediaUrl = replyTo['mediaUrl']?.toString();
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isMe ? Colors.white : AppColors.primary;
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.black.withValues(alpha: 0.14)
            : (isDark
                ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
                : colorScheme.surface.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: isRtl ? BorderSide.none : BorderSide(color: accentColor, width: 3.5),
          right: isRtl ? BorderSide(color: accentColor, width: 3.5) : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    senderName.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isMe ? Colors.white : AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text?.isNotEmpty == true ? text! : (type == 'image' ? 'Photo' : 'Message'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.85)
                          : colorScheme.onSurface.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            if (mediaUrl != null && mediaUrl.isNotEmpty) ...[
              const SizedBox(width: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CachedNetworkImage(
                  imageUrl: ImageUtils.formatImageUrl(mediaUrl),
                  width: 32,
                  height: 32,
                  fit: BoxFit.cover,
                  errorWidget: (context, url, error) => const SizedBox.shrink(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(dynamic message, bool isMe) {
    final senderObj = (message['sender'] is Map) ? message['sender'] as Map : null;
    final senderName = senderObj?['name'] ?? message['senderName'] ?? 'Unknown';
    final senderRole = senderObj?['role'] ?? message['senderRole'];
    final senderTitle = senderObj?['title']?.toString() ?? message['senderTitle']?.toString();
    final senderTitleAr = senderObj?['titleAr']?.toString() ?? message['senderTitleAr']?.toString();
    final isAr = Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ||
        Directionality.of(context) == ui.TextDirection.rtl;

    final localizedTitle = isAr
        ? (senderTitleAr?.trim().isNotEmpty == true ? senderTitleAr!.trim() : (senderTitle?.trim().isNotEmpty == true ? senderTitle!.trim() : null))
        : (senderTitle?.trim().isNotEmpty == true ? senderTitle!.trim() : (senderTitleAr?.trim().isNotEmpty == true ? senderTitleAr!.trim() : null));

    final time =
        _formatTime(DateTime.parse(message['createdAt']).toLocal());

    String displaySenderName = senderName;
    if (localizedTitle != null) {
      displaySenderName = '$senderName ($localizedTitle)';
    } else if (senderRole != null) {
      final roleUpper = senderRole.toString().toUpperCase();
      String roleLabel;
      if (isAr) {
        if (roleUpper.contains('DRIVER')) {
          roleLabel = 'سائق';
        } else if (roleUpper.contains('CUSTOMER')) {
          roleLabel = 'عميل';
        } else if (roleUpper.contains('ADMIN')) {
          roleLabel = 'إدارة';
        } else if (roleUpper.contains('VENDOR')) {
          roleLabel = 'المتجر';
        } else {
          roleLabel = senderRole.toString();
        }
      } else {
        roleLabel = senderRole
            .toString()
            .replaceAll('_', ' ')
            .toLowerCase()
            .split(' ')
            .map(
              (word) => word.isEmpty
                  ? ''
                  : '${word[0].toUpperCase()}${word.substring(1)}',
            )
            .join(' ');
      }
      displaySenderName = '$senderName ($roleLabel)';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 12, bottom: 4),
              child: Text(
                displaySenderName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  // Theme-aware: white name in dark mode, dark name in
                  // light mode. (AppColors.textSecondary is fixed black
                  // and was invisible on dark backgrounds.)
                  color: senderRole.toString().startsWith('VENDOR_')
                      ? AppColors.primary
                      : (Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : AppColors.textPrimary),
                  letterSpacing: Localizations.localeOf(context).languageCode == 'ar' ? null : 0.5,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: isMe
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMe) ...[
                AppNetworkAvatar(
                  imageUrl: ImageUtils.formatImageUrl(
                    (senderObj?['avatar'] ?? message['senderAvatar'])?.toString(),
                  ),
                  size: 24,
                  fallbackIcon: Icons.person_rounded,
                  fallbackIconSize: 13,
                  fallbackText: senderName.toString(),
                  preferInitialFallback: true,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  foregroundColor: AppColors.primary,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: isMe ? AppColors.primaryGradient : null,
                    color: isMe 
                        ? null 
                        : (Theme.of(context).brightness == Brightness.dark ? AppColors.surfaceDark : AppColors.surface),
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: const Radius.circular(18),
                      topEnd: const Radius.circular(18),
                      bottomStart: Radius.circular(isMe ? 18 : 4),
                      bottomEnd: Radius.circular(isMe ? 4 : 18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (message['replyTo'] != null)
                        _buildAdminQuotedReply(message['replyTo'], isMe),
                      if (message['type']?.toString().toUpperCase() == 'IMAGE' ||
                          message['type']?.toString().toUpperCase() == 'VIDEO')
                        if (message['isUploading'] == true ||
                            message['mediaUrl'] == null)
                          _buildAdminUploadingMedia(message, isMe)
                        else if (message['type']?.toString().toUpperCase() == 'VIDEO')
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: VideoPreviewWidget(
                              url: message['mediaUrl'].toString(),
                              localFilePath: message['localFilePath']?.toString(),
                              isMe: isMe,
                              primaryColor: AppColors.primary,
                              metadata: message['metadata'] is Map
                                  ? Map<String, dynamic>.from(
                                      message['metadata'] as Map,
                                    )
                                  : null,
                              formatImageUrl: ImageUtils.formatImageUrl,
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.6,
                                  maxHeight: 250,
                                ),
                                child: Image.network(
                                  ImageUtils.formatImageUrl(
                                    message['mediaUrl'],
                                  ),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                      if (message['type']?.toString().toUpperCase() == 'AUDIO')
                        if (message['isUploading'] == true ||
                            message['mediaUrl'] == null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: isMe
                                      ? Colors.white
                                      : AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)!.voiceMessage,
                                style: TextStyle(
                                  color: isMe || Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ],
                          )
                        else
                          WaveformAudioWidget(
                            url: ImageUtils.formatImageUrl(message['mediaUrl']),
                            isMe: isMe,
                            primaryColor: AppColors.primary,
                            metadata: message['metadata'] is Map
                                ? Map<String, dynamic>.from(message['metadata'] as Map)
                                : null,
                          ),
                      if (message['type']?.toString().toUpperCase() == 'FILE' &&
                          message['mediaUrl'] != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.file,
                              color: isMe ? Colors.white : AppColors.primary,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'File Attachment',
                                style: TextStyle(
                                  color: isMe || Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (message['type']?.toString().toUpperCase() == 'LOCATION')
                        _buildLocationWidget(Map<String, dynamic>.from(message), isMe),
                      if (message['metadata'] is Map &&
                          (message['metadata']['type'] == 'OFFER' ||
                              message['type']?.toString().toUpperCase() == 'PRODUCT') &&
                          message['metadata']['product'] is Map)
                        _buildAdminOfferCard(
                          message['metadata'] as Map,
                          message['metadata']['product'] as Map,
                          isMe,
                        )
                      else if (message['text'] != null &&
                          message['text'].toString().isNotEmpty &&
                          (message['type']?.toString().toUpperCase() != 'LOCATION' ||
                              !message['text'].toString().startsWith('Shared location:')))
                        Builder(
                          builder: (context) {
                            final msgText = (message['text'] ?? '').toString();
                            final hasAr = RegExp(r'[\u0600-\u06FF]').hasMatch(msgText);
                            final hasLat = RegExp(r'[A-Za-z]').hasMatch(msgText);
                            return Text(
                              msgText,
                              textDirection: hasAr
                                  ? ui.TextDirection.rtl
                                  : (hasLat ? ui.TextDirection.ltr : null),
                              style: TextStyle(
                                color: isMe || Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white
                                    : AppColors.textPrimary,
                                fontSize: 15,
                                height: 1.4,
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Directionality(
                            textDirection: ui.TextDirection.ltr,
                            child: Text(
                              time,
                              style: TextStyle(
                                fontSize: 10,
                                color: isMe
                                    ? Colors.white.withValues(alpha: 0.7)
                                    : (Theme.of(context).brightness == Brightness.dark ? Colors.white60 : AppColors.textMuted),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 4),
                            Icon(
                              message['isRead'] == true ? Icons.done_all : Icons.done,
                              size: 13,
                              color: message['isRead'] == true
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.6),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (isMe) const SizedBox(width: 4),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAdminUploadingMedia(dynamic message, bool isMe) {
    final localPath = message['localFilePath']?.toString();
    final hasLocal = localPath != null && localPath.isNotEmpty && File(localPath).existsSync();
    final uploadProgress = message['uploadProgress'] is num
        ? (message['uploadProgress'] as num).toDouble()
        : null;
    final isVideo = message['type']?.toString().toUpperCase() == 'VIDEO';
    final maxW = MediaQuery.of(context).size.width * 0.6;
    const double maxH = 180.0;
    final isAr = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: maxW,
          height: maxH,
          color: Colors.black26,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!isVideo && hasLocal)
                Image.file(
                  File(localPath),
                  width: maxW,
                  height: maxH,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Icon(LucideIcons.image, color: Colors.white54, size: 36),
                  ),
                )
              else if (isVideo)
                Container(
                  width: maxW,
                  height: maxH,
                  color: const Color(0xFF1E293B),
                  child: Center(
                    child: Icon(
                      LucideIcons.video,
                      size: 44,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              Positioned.fill(
                child: Container(color: Colors.black.withValues(alpha: 0.42)),
              ),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        value: (uploadProgress != null && uploadProgress > 0.02)
                            ? uploadProgress
                            : null,
                        strokeWidth: 3.5,
                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    Icon(
                      isVideo ? LucideIcons.video : LucideIcons.arrowUp,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ],
                ),
              ),
              Positioned(
                bottom: 8,
                left: 8,
                right: 8,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      uploadProgress != null
                          ? '${(uploadProgress * 100).toInt()}% • ${(isAr ? "جارٍ الرفع..." : "Uploading...")}'
                          : (isAr ? 'جارٍ الرفع...' : 'Uploading...'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminOfferCard(Map metadata, Map product, bool isMe) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAr = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
    final rawItems = metadata['items'] is List
        ? (metadata['items'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];
    final isMultiItem = rawItems.length > 1 ||
        (rawItems.length == 1 &&
            (rawItems.first['variantName'] != null ||
                (rawItems.first['options'] is List &&
                    (rawItems.first['options'] as List).isNotEmpty) ||
                ((int.tryParse(rawItems.first['quantity']?.toString() ?? '1') ??
                        1) >
                    1)));
    final isCustomTotal = !isMultiItem &&
        (metadata['isCustomTotal'] == true || product['isCustomTotal'] == true);
    final isRedeemed =
        metadata['redeemedOrderId'] != null || metadata['redeemedAt'] != null;
    final name = rawItems.length > 1
        ? (isAr
            ? (rawItems.length == 2
                ? 'عرض طلب (صنفان)'
                : (rawItems.length <= 10
                    ? 'عرض طلب (${rawItems.length} أصناف)'
                    : 'عرض طلب (${rawItems.length} صنف)'))
            : 'Order Offer (${rawItems.length} items)')
        : (isCustomTotal
            ? (isAr ? 'إجمالي الطلب' : 'Order Total')
            : (isAr &&
                    product['nameAr'] != null &&
                    product['nameAr'].toString().isNotEmpty
                ? product['nameAr'].toString()
                : (product['name']?.toString() ?? 'Offer')));
    final rawNotes = metadata['notes']?.toString().trim();
    final rawDesc = (rawNotes != null && rawNotes.isNotEmpty)
        ? rawNotes
        : (isAr
            ? (product['descriptionAr'] ?? product['description'])
                ?.toString()
                .trim()
            : (product['description'] ?? product['descriptionAr'])
                ?.toString()
                .trim());
    final priceNum = double.tryParse(
          (metadata['totalPrice'] ?? product['price'] ?? product['basePrice'] ?? 0)
              .toString(),
        ) ??
        0.0;
    final priceLabel = priceNum == priceNum.roundToDouble()
        ? priceNum.round().toString()
        : priceNum.toStringAsFixed(2);
    final img =
        !isMultiItem ? (product['imageUrl'] ?? product['image'])?.toString() : null;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.65,
      ),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.white.withValues(alpha: 0.12)
            : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isMe
              ? Colors.white.withValues(alpha: 0.25)
              : AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                isCustomTotal ? LucideIcons.receipt : LucideIcons.package,
                color: isMe ? Colors.white : AppColors.primary,
                size: 17,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  isCustomTotal
                      ? (isAr ? 'طلب غير موجود بالقائمة' : 'Unlisted Order')
                      : (isAr ? 'عرض خاص تم إرساله' : 'Sent Custom Offer'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isMe ? Colors.white : AppColors.primary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              if (isRedeemed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isAr ? 'تم الطلب' : 'Ordered',
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          if (img != null && img.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                ImageUtils.formatImageUrl(img),
                width: double.infinity,
                height: 110,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 110,
                  color: Colors.black12,
                  child: const Center(
                    child: Icon(LucideIcons.image, color: Colors.white54, size: 28),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            name,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: isMe || isDark ? Colors.white : AppColors.textPrimary,
            ),
          ),
          if (rawItems.isNotEmpty && isMultiItem) ...[
            const SizedBox(height: 6),
            ...rawItems.map((it) {
              final itName = isAr &&
                      (it['nameAr']?.toString().trim().isNotEmpty ?? false)
                  ? it['nameAr'].toString().trim()
                  : (it['name']?.toString().trim() ?? '');
              final vName = isAr &&
                      (it['variantNameAr']?.toString().trim().isNotEmpty ??
                          false)
                  ? it['variantNameAr'].toString().trim()
                  : (it['variantName']?.toString().trim() ?? '');
              final qty = int.tryParse((it['quantity'] ?? 1).toString()) ?? 1;
              final opts = it['options'] is List
                  ? (it['options'] as List).whereType<Map>().toList()
                  : const <Map>[];
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '$qty× $itName${vName.isNotEmpty ? ' ($vName)' : ''}${opts.isNotEmpty ? ' (+${opts.length})' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isMe || isDark
                        ? Colors.white.withValues(alpha: 0.9)
                        : AppColors.textPrimary,
                  ),
                ),
              );
            }),
          ],
          if (rawDesc != null && rawDesc.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              rawDesc,
              style: TextStyle(
                fontSize: 12,
                color: isMe
                    ? Colors.white.withValues(alpha: 0.85)
                    : (isDark ? Colors.white70 : Colors.black54),
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '$priceLabel ${isAr ? 'ج.م' : 'EGP'}',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: isMe ? Colors.white : AppColors.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationWidget(Map<String, dynamic> message, bool isMe) {
    double? lat;
    double? lng;
    final meta = message['metadata'];
    if (meta is Map) {
      lat = double.tryParse(meta['lat']?.toString() ?? '');
      lng = double.tryParse(meta['lng']?.toString() ?? '');
    }
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final hasCoords = lat != null && lng != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMe
            ? Colors.white.withValues(alpha: 0.15)
            : (Theme.of(context).brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.05)
                : AppColors.surface),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe
              ? Colors.white.withValues(alpha: 0.25)
              : (Theme.of(context).brightness == Brightness.dark
                  ? AppColors.borderDark
                  : AppColors.borderLight),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.mapPin,
                  color: AppColors.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isAr ? 'موقع محدد' : 'Shared Location',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isMe || Theme.of(context).brightness == Brightness.dark
                      ? Colors.white
                      : AppColors.textPrimary,
                ),
              ),
            ],
          ),
          if (hasCoords) ...[
            const SizedBox(height: 6),
            Text(
              '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
              style: TextStyle(
                fontSize: 12,
                color: isMe
                    ? Colors.white.withValues(alpha: 0.8)
                    : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => MapNavigationLauncher.launchLocation(
                latitude: lat!,
                longitude: lng!,
                context: context,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isMe ? Colors.white : AppColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.externalLink,
                      size: 13,
                      color: isMe ? AppColors.primary : Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isAr ? 'فتح في الخريطة' : 'Open in Maps',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isMe ? AppColors.primary : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInput() {
    final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = viewInsetsBottom > 0 ? 8.0 : (MediaQuery.of(context).padding.bottom + 8.0);
    if (_isConversationClosed) {
      final isAr = Localizations.localeOf(context).languageCode == 'ar';
      return Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.surfaceDark
            : AppColors.surface,
        child: Text(
          isAr ? 'تم إغلاق هذه المحادثة' : 'This conversation is closed',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsetsDirectional.only(
        start: 12,
        end: 12,
        bottom: bottomPadding,
        top: 10,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark ? AppColors.surfaceDark : AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Directionality(
        textDirection: ui.TextDirection.ltr,
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                if (_isRecording) {
                  _stopRecording();
                } else {
                  _startRecording();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isRecording
                      ? AppColors.error.withValues(alpha: 0.1)
                      : AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isRecording
                        ? AppColors.error.withValues(alpha: 0.3)
                        : AppColors.primary.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Icon(
                  _isRecording ? LucideIcons.send : LucideIcons.mic,
                  color: _isRecording ? AppColors.error : AppColors.primary,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05),
                  ),
                ),
                child: Row(
                  children: [
                    _isRecording
                        ? Expanded(
                            child: Row(
                              children: [
                                const SizedBox(width: 12),
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AppColors.error,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_recordingDuration.inMinutes.toString().padLeft(2, "0")}:${(_recordingDuration.inSeconds % 60).toString().padLeft(2, "0")}',
                                  style: const TextStyle(
                                    color: AppColors.error,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: TextButton.icon(
                                      onPressed: _cancelRecording,
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      icon: const Icon(
                                        LucideIcons.x,
                                        size: 14,
                                        color: AppColors.error,
                                      ),
                                      label: Text(
                                        AppLocalizations.of(context)!.cancel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.error,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ),
                          )
                        : Expanded(
                            child: Directionality(
                              textDirection: Directionality.of(context),
                              child: TextField(
                                controller: _controller,
                                focusNode: _focusNode,
                                style: TextStyle(
                                  color: Theme.of(context).brightness == Brightness.dark 
                                      ? Colors.white 
                                      : AppColors.textPrimary,
                                  fontSize: 15,
                                ),
                                decoration: InputDecoration(
                                  hintText: AppLocalizations.of(
                                    context,
                                  )!.typeYourMessage,
                                  hintStyle: const TextStyle(
                                    
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                          ),
                    if (!_isRecording)
                      IconButton(
                        icon: const Icon(
                          LucideIcons.paperclip,
                          size: 18,
                        ),
                        onPressed: _pickDocument,
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        constraints: const BoxConstraints(),
                        tooltip: Localizations.localeOf(context).languageCode == 'ar'
                            ? 'مشاركة الوسائط'
                            : 'Share Media',
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: _sendMessage,
              child: Container(
                height: 44,
                width: 44,
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                      spreadRadius: -2,
                    ),
                  ],
                ),
                child: Icon(
                  LucideIcons.send,
                  color: Theme.of(context).colorScheme.onSurface,
                  size: 18,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    return DateFormat.jm().format(time);
  }
}

