import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core.dart'
    show
        AppOrderType,
        OrderActivityHelper,
        OrderTypeHelper,
        SocketEvent,
        VehicleTypeHelper,
        orderRevisionOf,
        orderRevisionTrackerProvider;
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/floating_cart_overlay.dart';
import '../../../../core/utils/image_utils.dart';
import '../widgets/rate_order_bottom_sheet.dart';
import '../../../../core/services/socket_service.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart'
    show
        AppConfirmDialog,
        AppNetworkAvatar,
        MediaPermissionHelper,
        OrderProgressStepItem,
        OrderStatusProgressLine;
import '../providers/orders_provider.dart';
import '../utils/wallet_payment_helper.dart';

double _parseDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0.0;
}

Map<String, dynamic>? _resolveGroupDriver(Map<String, dynamic> order) {
  final groups = order['deliveryGroups'];
  if (groups is! List) return null;
  for (final g in groups) {
    if (g is! Map) continue;
    if (g['status']?.toString() == 'CANCELLED') continue;
    final drv = g['primaryDriver'] ?? g['driver'];
    if (drv is Map) return Map<String, dynamic>.from(drv);
  }
  return null;
}

bool _hasPendingReviews(Map<String, dynamic> order) {
  final reviewsRaw = order['reviews'];
  if (reviewsRaw is! List) {
    return order['review'] == null;
  }
  final reviews = reviewsRaw.whereType<Map>().toList();
  final ratedFulfillments = reviews
      .map((r) => r['fulfillmentId']?.toString())
      .whereType<String>()
      .toSet();
  final ratedGroups = reviews
      .map((r) => r['deliveryGroupId']?.toString())
      .whereType<String>()
      .toSet();

  final orderType = OrderTypeHelper.resolve(order);
  final fulfillments = order['vendorFulfillments'];
  if (orderType.isStandard && fulfillments is List && fulfillments.isNotEmpty) {
    final anyUnratedFulfillment = fulfillments.whereType<Map>().any((f) {
      final fid = f['id']?.toString();
      final status = f['status']?.toString() ?? '';
      return fid != null &&
          status != 'REJECTED' &&
          status != 'CANCELLED' &&
          !ratedFulfillments.contains(fid);
    });
    if (anyUnratedFulfillment) return true;
  }

  final groups = order['deliveryGroups'];
  if (groups is List && groups.isNotEmpty) {
    final anyUnratedGroup = groups.whereType<Map>().any((g) {
      final gid = g['id']?.toString();
      final status = g['status']?.toString() ?? '';
      final driver = g['primaryDriver'] ?? g['driver'];
      final hasDriver = g['primaryDriverId'] != null ||
          (driver is Map && driver['id'] != null);
      return gid != null &&
          status == 'DELIVERED' &&
          hasDriver &&
          !ratedGroups.contains(gid);
    });
    if (anyUnratedGroup) return true;
    return false;
  }

  return reviews.isEmpty && order['review'] == null;
}

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

String _translateStatus(
  String status,
  bool isArabic, {
  AppOrderType orderType = AppOrderType.standard,
}) {
  return OrderTypeHelper.customerStatusLabel(
    orderType,
    status,
    isArabic: isArabic,
  );
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _activeScrollController = ScrollController();
  final ScrollController _pastScrollController = ScrollController();
  late final void Function(dynamic) _socketHandler;
  StreamSubscription<dynamic>? _statusSub;
  StreamSubscription<dynamic>? _fulfillmentSub;
  StreamSubscription<dynamic>? _assistSub;
  final Map<String, XFile?> _receiptFiles = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    unawaited(CustomerPaymentPreferenceStore.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    }));

    _socketHandler = (data) {
      // Fast local flip only — the global order listener owns the throttled
      // list refresh, so one socket event no longer triggers duplicate GETs.
      if (data != null && data['orderId'] != null) {
        final orderId = data['orderId'].toString();
        // Ignore events older than the revision this screen already shows, so
        // an out-of-order delivery cannot flip a card back to a past status.
        final revisions = ref.read(orderRevisionTrackerProvider);
        if (!revisions.accept(orderId, orderRevisionOf(data))) return;
        final newStatus = data['newStatus'] ??
            data['status'] ??
            data['orderStatus'] ??
            data['parentStatus'];
        if (newStatus != null) {
          ref.read(ordersProvider.notifier).updateOrderStatusFast(orderId, newStatus.toString());
        }
      }
    };

    _activeScrollController.addListener(() {
      if (_activeScrollController.position.pixels >= _activeScrollController.position.maxScrollExtent - 200) {
        ref.read(ordersProvider.notifier).loadMoreActive();
      }
    });

    _pastScrollController.addListener(() {
      if (_pastScrollController.position.pixels >= _pastScrollController.position.maxScrollExtent - 200) {
        ref.read(ordersProvider.notifier).loadMorePast();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupSockets();
    });
  }

  void _setupSockets() {
    final socket = ref.read(socketServiceProvider);
    _statusSub?.cancel();
    _fulfillmentSub?.cancel();
    _assistSub?.cancel();
    _statusSub = socket.onEvent(SocketEvent.orderStatus.eventName).listen(_socketHandler);
    _fulfillmentSub = socket
        .onEvent(SocketEvent.orderFulfillmentUpdated.eventName)
        .listen(_socketHandler);
    _assistSub = socket
        .onEvent(SocketEvent.orderAssistProposed.eventName)
        .listen(_socketHandler);
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _fulfillmentSub?.cancel();
    _assistSub?.cancel();

    _tabController.dispose();
    _activeScrollController.dispose();
    _pastScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final ordersState = ref.watch(ordersProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          s.navOrders,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: AppColors.primary,
          tabs: [
            Tab(text: s.isArabic ? 'الطلبات الحالية' : 'Active Orders'),
            Tab(text: s.isArabic ? 'الطلبات السابقة' : 'Past Orders'),
          ],
        ),
      ),
      body: Stack(
        children: [
          TabBarView(
            controller: _tabController,
            children: [
              _buildList(
                ordersState.activeOrders,
                ordersState.isLoading,
                ordersState.isLoadingMoreActive,
                _activeScrollController,
                s,
              ),
              _buildList(
                ordersState.pastOrders,
                ordersState.isLoading,
                ordersState.isLoadingMorePast,
                _pastScrollController,
                s,
              ),
            ],
          ),
          const FloatingCartOverlay(),
        ],
      ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> orders, bool isInitialLoading, bool isLoadingMore, ScrollController controller, AppStrings s) {
    if (isInitialLoading && orders.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long_outlined, size: 80, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              s.noResults,
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.grey,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: orders.length + (isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == orders.length) {
          return const Center(child: Padding(
            padding: EdgeInsets.all(16.0),
            child: CircularProgressIndicator(color: AppColors.primary),
          ));
        }
        final order = orders[index];
        return _buildOrderCard(context, ref, order, s);
      },
    );
  }

  Widget _buildStatusTimeline(
    String status,
    AppOrderType orderType,
    AppStrings s, {
    Map<String, dynamic>? order,
  }) {
    final currentStep = OrderTypeHelper.currentProgressStepIndex(
      orderType,
      status,
      order: order,
    );
    if (currentStep < 0) return const SizedBox.shrink();

    final steps = OrderTypeHelper.progressSteps(
      orderType,
      isArabic: s.isArabic,
      order: order,
    )
        .map(
          (step) => OrderProgressStepItem(
            label: step.label,
            icon: OrderStatusProgressLine.iconForStageKey(step.key),
            subtitle: step.subtitle,
          ),
        )
        .toList();

    return OrderStatusProgressLine(
      steps: steps,
      currentStep: currentStep,
      activeStatusLabel: OrderTypeHelper.activeProgressStatusLabel(
        orderType,
        status,
        isArabic: s.isArabic,
        order: order,
      ),
      accentColor: AppColors.primary,
    );
  }

  Future<void> _pickUpfrontReceipt(String orderId) async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        imageQuality: 80,
      );
      if (file != null && mounted) {
        setState(() => _receiptFiles[orderId] = file);
      }
    } catch (e) {
      if (mounted) {
        MediaPermissionHelper.handlePickerError(e, context: context);
      }
    }
  }

  List<Widget> _buildUpfrontSection(
    Map<String, dynamic> order,
    AppStrings s,
  ) {
    final orderId = order['id']?.toString() ?? '';
    final upfront =
        double.tryParse(order['upfrontAmount']?.toString() ?? '0') ?? 0.0;
    final total =
        double.tryParse((order['grandTotal'] ?? order['total'])?.toString() ?? '0') ?? 0.0;
    // Cash on delivery with an upfront requirement: the customer pays the
    // upfront first. Mobile wallet / InstaPay: always the whole amount.
    final isUpfront =
        (order['paymentMethod']?.toString() ?? '') == 'CASH_ON_DELIVERY' &&
            upfront > 0;
    final amountDue = isUpfront ? upfront : total;
    final paidClaimed = (order['paymentStatus']?.toString() ?? '') == 'PAID';
    final receiptFile = _receiptFiles[orderId];
    return [
      Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                isUpfront
                    ? (s.isArabic
                        ? 'المبلغ المقدم المطلوب دفعه أولاً: ${amountDue.toStringAsFixed(0)} ${s.egp}'
                        : 'Upfront amount to pay first: ${amountDue.toStringAsFixed(0)} ${s.egp}')
                    : (s.isArabic
                        ? 'المبلغ المطلوب تحويله: ${amountDue.toStringAsFixed(0)} ${s.egp}'
                        : 'Amount to transfer: ${amountDue.toStringAsFixed(0)} ${s.egp}'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Builder(
              builder: (context) {
                final filteredWallets = WalletPaymentHelper.filterDriverWallets(
                  ((order['driver'] ?? _resolveGroupDriver(order))?['mobileWallets']
                          as List?) ??
                      const [],
                  preferredChannel: CustomerPaymentPreferenceStore.getSync(
                    orderId,
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: AppColors.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            paidClaimed
                                ? (s.isArabic
                                    ? 'تم إرسال تأكيدك. بانتظار أن يؤكد الكابتن استلام المبلغ.'
                                    : 'Your confirmation was sent. Waiting for the driver to confirm receipt.')
                                : WalletPaymentHelper.transferInstruction(
                                    filtered: filteredWallets,
                                    isArabic: s.isArabic,
                                  ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...filteredWallets.wallets.map((wallet) {
                      final walletNum =
                          (wallet['number'] ?? wallet['walletNumber'] ?? '')
                              .toString();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    WalletPaymentHelper.providerLabel(
                                      wallet,
                                      isArabic: s.isArabic,
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    walletNum,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: walletNum),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      s.isArabic
                                          ? 'تم نسخ الرقم: $walletNum'
                                          : 'Number copied: $walletNum',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy, size: 16),
                              label: Text(s.isArabic ? 'نسخ' : 'Copy'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                minimumSize: Size.zero,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      if (!paidClaimed) ...[
        OutlinedButton.icon(
          onPressed: () => _pickUpfrontReceipt(orderId),
          icon: const Icon(Icons.receipt_long_rounded),
          label: Text(
            receiptFile != null
                ? (receiptFile.name.isNotEmpty
                    ? receiptFile.name
                    : (s.isArabic ? 'تم إرفاق الإيصال' : 'Receipt attached'))
                : (s.isArabic
                    ? 'إرفاق لقطة شاشة من التحويل (إجباري)'
                    : 'Attach transfer screenshot (required)'),
          ),
        ),
        if (receiptFile != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              File(receiptFile.path),
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
            ),
          ),
        ],
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: () async {
            if (receiptFile == null) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(s.isArabic
                      ? 'يرجى إرفاق لقطة الشاشة أولاً'
                      : 'Please attach the screenshot first')));
              return;
            }
            // Show confirmation dialog before marking as paid
            final confirm = await AppConfirmDialog.show(
              context,
              title: s.isArabic ? 'تأكيد الدفع' : 'Confirm Payment',
              message: s.isArabic
                  ? 'هل أنت متأكد من تحويل المبلغ المطلوب إلى المندوب؟'
                  : 'Are you sure you transferred the required amount to the driver?',
              confirmLabel: s.isArabic ? 'نعم، حولت' : 'Yes, I paid',
              cancelLabel: s.cancel,
              icon: LucideIcons.checkCircle2,
              confirmIcon: LucideIcons.check,
            );

                    if (confirm == true && mounted) {
                      final res = await ref
                          .read(ordersProvider.notifier)
                          .markPaymentPaid(
                            order['id'],
                            receiptPath: receiptFile.path,
                          );
                      if (!mounted) return;
                      if (res) {
                        setState(() => _receiptFiles.remove(orderId));
                      }
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(res
                              ? (s.isArabic
                                  ? 'تم تأكيد الدفع وجاري مراجعة المندوب'
                                  : 'Payment confirmed, waiting for driver to verify')
                              : (s.isArabic
                                  ? 'فشل التأكيد. حاول مرة أخرى.'
                                  : 'Confirmation failed. Try again.')),
                          backgroundColor:
                              res ? null : Colors.red));
                    }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 45),
          ),
          child: Text(s.isArabic
              ? 'لقد قمت بتحويل المبلغ'
              : 'I transferred the amount'),
        ),
      ],
    ];
  }

  Widget _buildOrderCard(BuildContext context, WidgetRef ref, Map<String, dynamic> order, AppStrings s) {
    final orderType = OrderTypeHelper.resolve(order);
    final isNonStandard = orderType.isNonStandard;
    final assignedDriver = order['driver'] is Map
        ? Map<String, dynamic>.from(order['driver'] as Map)
        : _resolveGroupDriver(order);
    final customerMap = order['customer'] is Map
        ? Map<String, dynamic>.from(order['customer'] as Map)
        : null;
    final fulfillments = (order['vendorFulfillments'] as List<dynamic>?) ?? [];
    final rawItems = (order['items'] as List<dynamic>?) ?? [];
    final items = rawItems.isNotEmpty
        ? rawItems
        : fulfillments
            .whereType<Map>()
            .expand((f) => (f['items'] as List<dynamic>?) ?? const [])
            .toList();
    final vendor = order['vendor'] as Map<String, dynamic>?;
    final vendorBranch = order['vendorBranch'] as Map<String, dynamic>?;

    String baseVendorName;
    String? vendorLogoUrl = (vendor?['logo'] ?? vendor?['logoUrl'])?.toString();

    if (fulfillments.length > 1 || (vendor == null && fulfillments.isNotEmpty)) {
      final countsByVendor = <String, int>{};
      for (final f in fulfillments) {
        if (f is Map && f['vendorId'] != null) {
          final vid = f['vendorId'].toString();
          countsByVendor[vid] = (countsByVendor[vid] ?? 0) + 1;
        }
      }
      final names = <String>[];
      for (final f in fulfillments) {
        if (f is Map) {
          final v = f['vendor'] as Map<String, dynamic>?;
          final b = f['vendorBranch'] as Map<String, dynamic>?;
          if (v != null) {
            final name = s.isArabic
                ? (v['storeNameAr'] ?? v['storeName'])
                : (v['storeName'] ?? v['storeNameAr']);
            if (name != null && name.toString().trim().isNotEmpty) {
              final vid = f['vendorId']?.toString();
              final isRepeatedVendor =
                  vid != null && (countsByVendor[vid] ?? 0) > 1;
              final bName = s.isArabic
                  ? (b?['nameAr'] ?? b?['name'])
                  : (b?['name'] ?? b?['nameAr']);
              final label = isRepeatedVendor &&
                      bName != null &&
                      bName.toString().trim().isNotEmpty
                  ? '${name.toString().trim()} (${bName.toString().trim()})'
                  : name.toString().trim();
              if (!names.contains(label)) {
                names.add(label);
              }
            }
            if (vendorLogoUrl == null || vendorLogoUrl.trim().isEmpty) {
              vendorLogoUrl = (v['logo'] ?? v['logoUrl'])?.toString();
            }
          }
        }
      }
      baseVendorName = names.isNotEmpty ? names.join(' + ') : s.vendor;
    } else if (vendor != null && (vendor['storeName'] != null || vendor['storeNameAr'] != null)) {
      baseVendorName = s.isArabic
          ? (vendor['storeNameAr'] ?? vendor['storeName'] ?? s.vendor)
          : (vendor['storeName'] ?? vendor['storeNameAr'] ?? s.vendor);
    } else {
      baseVendorName = s.vendor;
    }

    final branchName = vendorBranch != null
        ? (s.isArabic ? (vendorBranch['nameAr'] ?? vendorBranch['name']) : (vendorBranch['name'] ?? vendorBranch['nameAr']))?.toString()
        : null;
    final vendorName = (branchName != null && branchName.isNotEmpty && fulfillments.length <= 1)
        ? '$baseVendorName • $branchName'
        : baseVendorName;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final status = order['status'] as String? ?? 'PENDING';
    final bool isCancelled = status == 'CANCELLED';
    final bool areFeesFinalized = !isCancelled;

    final subtotal = _parseDouble(order['subtotal']);
    
    final rawDeliveryFee = order['deliveryFee'];
    final driverBonusFee = _parseDouble(order['driverBonusFee']);
    final bonusPaidByCustomer = order['driverBonusPaidByCustomer'] == true;
    final deliveryFee = _parseDouble(rawDeliveryFee) +
        (bonusPaidByCustomer ? driverBonusFee : 0.0);
    final financialsMap =
        order['financials'] is Map ? order['financials'] as Map : null;
    final mvDeliveryDiscountPercent = _parseDouble(
      order['multiVendorDeliveryDiscountPercent'] ??
          financialsMap?['multiVendorDeliveryDiscountPercent'],
    );
    final mvDeliveryDiscountAmount = _parseDouble(
      order['multiVendorDeliveryDiscountAmount'] ??
          financialsMap?['multiVendorDeliveryDiscountAmount'],
    );
    final hasMvDeliveryDiscount =
        rawDeliveryFee != null &&
        mvDeliveryDiscountPercent > 0 &&
        mvDeliveryDiscountAmount > 0;
    final displayedDeliveryFee =
        hasMvDeliveryDiscount
            ? deliveryFee + mvDeliveryDiscountAmount
            : deliveryFee;
    final mvPctText = mvDeliveryDiscountPercent ==
            mvDeliveryDiscountPercent.roundToDouble()
        ? mvDeliveryDiscountPercent.round().toString()
        : mvDeliveryDiscountPercent.toStringAsFixed(1);
    
    final rawServiceFee = order['serviceFee'];
    final serviceFee = _parseDouble(rawServiceFee);
    
    final rawTax = order['tax'];
    final tax = _parseDouble(rawTax);

    final discount = _parseDouble(order['discount']);

    // Total is calculated directly by the backend
    final rawTotal = order['total'] ?? order['totalFee'] ?? order['grandTotal'];
    final total = _parseDouble(rawTotal);
    final totalSavings =
        (hasMvDeliveryDiscount ? mvDeliveryDiscountAmount : 0.0) +
        (discount > 0 ? discount : 0.0);
    final hasAnyDiscount = areFeesFinalized && rawTotal != null && totalSavings > 0;
    final totalBeforeDiscount = total + totalSavings;

    Color statusColor = AppColors.primary;
    Color statusBgColor = AppColors.primary.withValues(alpha: 0.1);

    if (status == 'DELIVERED') {
      statusColor = AppColors.success;
      statusBgColor = AppColors.success.withValues(alpha: 0.1);
    } else if (status == 'CANCELLED') {
      statusColor = Colors.red;
      statusBgColor = Colors.red.withValues(alpha: 0.1);
    } else if (status == 'PENDING_PAYMENT') {
      statusColor = Colors.purple;
      statusBgColor = Colors.purple.withValues(alpha: 0.1);
    } else if (status != 'PENDING') {
      statusColor = Colors.blue;
      statusBgColor = Colors.blue.withValues(alpha: 0.1);
    }

    final cancelledByActor =
        isCancelled ? OrderActivityHelper.resolveCancelledBy(order) : null;

    final isActivelySearching = isNonStandard &&
        (status == 'PENDING' ||
            status == 'ACCEPTED' ||
            status == 'LOOKING_FOR_DRIVER');

    final isCustomSearchScreen = isNonStandard &&
        (isActivelySearching ||
            status == 'PENDING_PAYMENT' ||
            status == 'DRIVER_ASSIGNED' ||
            status == 'READY_FOR_PICKUP' ||
            status == 'PICKED_UP' ||
            status == 'PARTIALLY_PICKED_UP' ||
            (status == 'CANCELLED' &&
                order['driver'] == null &&
                order['driverId'] == null));

    final cardTitle = OrderTypeHelper.customerCardTitle(
      order,
      isArabic: s.isArabic,
      vendorFallback: s.vendor,
      resolvedVendorName: vendorName,
    );
    final rawOrderNo =
        (order['orderNumber'] ?? order['id'].toString().split('-').last.toUpperCase())
            .toString();
    final cardSubtitle = isNonStandard
        ? '${OrderTypeHelper.customerCardSubtitle(order, isArabic: s.isArabic, customDeliveryLabel: s.customDeliveryTitle)} • #$rawOrderNo'
        : '${s.orderNo}$rawOrderNo';
    final driverAvatar =
        (assignedDriver?['avatar'] ?? assignedDriver?['user']?['avatar'])
            ?.toString();

    return GestureDetector(
      onTap: () {
        if (isCustomSearchScreen) {
          context.push('/order-search/${order['id']}', extra: order);
        } else {
          context.push('/order-tracking/${order['id']}');
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            )
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppNetworkAvatar(
                  imageUrl: ImageUtils.formatImageUrl(
                    orderType.isRide
                        ? driverAvatar
                        : (orderType.isCustomDelivery ? null : vendorLogoUrl),
                  ),
                  size: 42,
                  borderRadius: orderType.isRide ? null : 10,
                  fallbackIcon: orderType.isRide
                      ? VehicleTypeHelper.icon(
                          assignedDriver?['vehicleType']?.toString() ??
                              order['requestedVehicleType']?.toString(),
                        )
                      : (orderType.isCustomDelivery
                          ? VehicleTypeHelper.icon(
                              assignedDriver?['vehicleType']?.toString() ??
                                  order['requestedVehicleType']?.toString(),
                            )
                          : Icons.storefront_rounded),
                  fallbackIconSize: 20,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  foregroundColor: AppColors.primary,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cardTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cardSubtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _translateStatus(status, s.isArabic, orderType: orderType),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),

          _buildStatusTimeline(status, orderType, s, order: order),

          if (cancelledByActor != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.red.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppNetworkAvatar(
                    imageUrl: cancelledByActor.resolvedAvatarUrl,
                    size: 32,
                    borderRadius:
                        cancelledByActor.role?.toUpperCase() == 'VENDOR_MEMBER'
                            ? 8
                            : null,
                    fallbackIcon: Icons.cancel_rounded,
                    fallbackIconSize: 16,
                    backgroundColor: Colors.red.withValues(alpha: 0.14),
                    foregroundColor: Colors.red,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              OrderActivityHelper.formatCanceledByHeadline(
                                cancelledByActor,
                                isArabic: s.isArabic,
                              ),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.red,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                OrderActivityHelper.roleLabel(
                                  cancelledByActor.role,
                                  isArabic: s.isArabic,
                                  isSystem: cancelledByActor.isSystem,
                                ),
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (cancelledByActor.reason != null &&
                            cancelledByActor.reason!.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${s.isArabic ? 'السبب:' : 'Reason:'} ${cancelledByActor.reason!.trim()}',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const Divider(height: 20),

          if (isNonStandard) ...[
            Row(
              children: [
                const Icon(Icons.circle, size: 10, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${OrderTypeHelper.pickupLabel(orderType, isArabic: s.isArabic)}: ${order['pickup'] ?? order['pickupAddress'] ?? ''}',
                    style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.location_on, size: 12, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${OrderTypeHelper.dropoffLabel(orderType, isArabic: s.isArabic)}: ${order['dropoff'] ?? order['deliveryAddress'] ?? ''}',
                    style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87),
                  ),
                ),
              ],
            ),
            if (orderType.isCustomDelivery &&
                (order['itemDetails']?.toString().trim().isNotEmpty ?? false)) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 13,
                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order['itemDetails'].toString().trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (assignedDriver != null &&
                ((assignedDriver['name']?.toString().trim().isNotEmpty ?? false) ||
                    (assignedDriver['vehicleType']?.toString().trim().isNotEmpty ??
                        false))) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.grey.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    AppNetworkAvatar(
                      imageUrl: ImageUtils.formatImageUrl(driverAvatar),
                      size: 28,
                      fallbackIcon: orderType.isRide
                          ? VehicleTypeHelper.icon(
                              assignedDriver['vehicleType']?.toString() ??
                                  order['requestedVehicleType']?.toString(),
                            )
                          : Icons.person_rounded,
                      fallbackIconSize: 15,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [
                          if (assignedDriver['name']?.toString().trim().isNotEmpty ??
                              false)
                            assignedDriver['name'].toString().trim(),
                          if (assignedDriver['vehicleType']
                                  ?.toString()
                                  .trim()
                                  .isNotEmpty ??
                              false)
                            VehicleTypeHelper.label(
                              assignedDriver['vehicleType'].toString(),
                              isArabic: s.isArabic,
                            ),
                          if (assignedDriver['vehiclePlate']
                                  ?.toString()
                                  .trim()
                                  .isNotEmpty ??
                              false)
                            assignedDriver['vehiclePlate'].toString().trim(),
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (orderType.isRide &&
                (customerMap?['name']?.toString().trim().isNotEmpty ?? false)) ...[
              const SizedBox(height: 6),
              Text(
                '${s.isArabic ? 'العميل' : 'Passenger'}: ${customerMap!['name'].toString().trim()}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white54 : Colors.grey.shade600,
                ),
              ),
            ],
          ] else
            ...items.map((i) {
              final product = i['product'] is Map ? i['product'] as Map : null;
              final variant = i['variant'] is Map ? i['variant'] as Map : null;
              final variantImg =
                  (variant?['imageUrl'] ?? variant?['image'])?.toString().trim();
              final productImgUrl = (variantImg != null && variantImg.isNotEmpty)
                  ? variantImg
                  : (product?['imageUrl'] ??
                          product?['image'] ??
                          i['imageUrl'] ??
                          i['image'])
                      ?.toString();
              final productName = i['productName'] ?? i['name'] ?? '';
              final bool isRejected = i['rejectedAt'] != null;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    AppNetworkAvatar(
                      imageUrl: ImageUtils.formatImageUrl(productImgUrl),
                      size: 32,
                      borderRadius: 8,
                      fallbackIcon: Icons.fastfood,
                      fallbackIconSize: 16,
                      backgroundColor:
                          isDark ? Colors.white12 : Colors.grey.shade100,
                      foregroundColor: Colors.grey,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${i['quantity']}x $productName${(i['variantName']?.toString().trim().isNotEmpty ?? false) ? ' (${i['variantName']})' : ''}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isRejected
                                        ? Colors.grey
                                        : (isDark ? Colors.white70 : Colors.black87),
                                    decoration: isRejected ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                              ),
                              if (i['selectedUnit']?.toString() == 'strip') ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    s.strip,
                                    style: const TextStyle(fontSize: 9, color: AppColors.primary, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                              if (isRejected) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    s.isArabic ? 'ملغي / مسترجع' : 'Cancelled',
                                    style: const TextStyle(fontSize: 9, color: Colors.red, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          for (final opt in ((i['selectedOptions'] as List?) ?? []))
                            if ((opt is Map) && (opt['optionName']?.toString().isNotEmpty ?? false))
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  '+ ${opt['optionName']}${(double.tryParse(opt['priceAdded']?.toString() ?? '0') ?? 0) > 0 ? ' (+${opt['priceAdded']} ${s.egp})' : ''}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    Text(
                      '${(i['totalPrice'] != null ? _parseDouble(i['totalPrice']) : (_parseDouble(i['price'] ?? i['unitPrice']) * (double.tryParse(i['quantity']?.toString() ?? '') ?? 1.0))).toStringAsFixed(0)} ${s.egp}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isRejected ? Colors.grey : (isDark ? Colors.white60 : Colors.grey.shade700),
                        decoration: isRejected ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ],
                ),
              );
            }),

          const Divider(height: 24),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                if (orderType.isStandard || subtotal > 0) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.subtotal,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.grey.shade600,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${subtotal.toStringAsFixed(2)} ${s.egp}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
                if (!isCancelled) ...[
                  if (orderType.isStandard || subtotal > 0)
                    const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          orderType.isRide
                              ? (s.isArabic ? 'أجرة الرحلة' : 'Ride Fare')
                              : (hasMvDeliveryDiscount
                                  ? (s.isArabic
                                      ? 'رسوم التوصيل (قبل الخصم)'
                                      : 'Delivery Fee (Before Discount)')
                                  : s.deliveryFee),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.grey.shade600,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          rawDeliveryFee == null 
                              ? (s.isArabic ? 'تحدد بعد قبول الكابتن' : 'Determined after driver match')
                              : (displayedDeliveryFee == 0
                                  ? (s.isArabic ? 'مجاني' : 'Free')
                                  : '${displayedDeliveryFee.toStringAsFixed(2)} ${s.egp}'),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            decoration: hasMvDeliveryDiscount
                                ? TextDecoration.lineThrough
                                : null,
                            color: rawDeliveryFee == null 
                                ? AppColors.primary 
                                : (displayedDeliveryFee == 0
                                    ? AppColors.success
                                    : (hasMvDeliveryDiscount
                                        ? (isDark ? Colors.white54 : Colors.grey.shade600)
                                        : (isDark ? Colors.white70 : Colors.black87))),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (rawDeliveryFee != null && mvDeliveryDiscountPercent > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            s.isArabic
                                ? 'خصم توصيل المتاجر المتعددة ($mvPctText٪)'
                                : 'Multi-Vendor Delivery Discount ($mvPctText%)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.success,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          mvDeliveryDiscountAmount > 0
                              ? '-${mvDeliveryDiscountAmount.toStringAsFixed(2)} ${s.egp}'
                              : (s.isArabic ? 'مُطبّق' : 'Applied'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    if (hasMvDeliveryDiscount) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              s.isArabic
                                  ? 'رسوم التوصيل (بعد الخصم)'
                                  : 'Delivery Fee (After Discount)',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${deliveryFee.toStringAsFixed(2)} ${s.egp}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ],
                if (serviceFee > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.isArabic ? 'رسوم الخدمة' : 'Service Fee',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.grey.shade600,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${serviceFee.toStringAsFixed(2)} ${s.egp}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
                if (tax > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.isArabic ? 'الضرائب والرسوم' : 'Taxes & Fees',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.grey.shade600,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${tax.toStringAsFixed(2)} ${s.egp}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
                if (discount > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          s.isArabic ? 'الخصم' : 'Discount',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.success,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '-${discount.toStringAsFixed(0)} ${s.egp}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.success,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const Divider(height: 24),

          if (hasAnyDiscount) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    s.isArabic ? 'الإجمالي قبل الخصم' : 'Total Before Discount',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${totalBeforeDiscount.toStringAsFixed(0)} ${s.egp}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    decoration: TextDecoration.lineThrough,
                    color: isDark ? Colors.white54 : Colors.grey.shade600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      areFeesFinalized
                          ? (hasAnyDiscount
                              ? (s.isArabic
                                  ? 'الإجمالي بعد الخصم'
                                  : 'Total After Discount')
                              : s.total)
                          : (orderType.isStandard
                              ? (s.isArabic ? 'المجموع المستحق حالياً' : 'Current Subtotal')
                              : (s.isArabic ? 'إجمالي رسوم الإلغاء' : 'Cancellation Total')),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    if (!areFeesFinalized && orderType.isStandard)
                      Text(
                        s.isArabic ? '(غير شامل التوصيل)' : '(Excl. delivery)',
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.white38 : Colors.grey.shade500,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                rawTotal == null 
                    ? '---' 
                    : '${total.toStringAsFixed(0)} ${s.egp}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  color: AppColors.primary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),

          if (status == 'PENDING' ||
              status == 'CHANGES_REQUESTED' ||
              status == 'ACCEPTED' ||
              status == 'LOOKING_FOR_DRIVER') ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _showCancelBottomSheet(
                      context,
                      ref,
                      order['id'],
                      s,
                      isDark,
                      orderType: orderType,
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red, width: 1.5),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      isNonStandard
                          ? (s.isArabic ? 'إلغاء البحث' : 'Cancel Search')
                          : (s.isArabic ? 'إلغاء الطلب' : 'Cancel Order'),
                      style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (status == 'PENDING_PAYMENT') ...[
            const SizedBox(height: 16),
            if (((order['driver'] ?? _resolveGroupDriver(order))?['mobileWallets']
                        as List?)
                    ?.isNotEmpty ??
                false)
              ..._buildUpfrontSection(order, s),
          ],
          if (status == 'DELIVERED' && _hasPendingReviews(order)) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  RateOrderBottomSheet.show(
                    context,
                    order['id'].toString(),
                    order: order,
                  );
                },
                icon: const Icon(Icons.star_rate_rounded, size: 20),
                label: Text(
                  OrderTypeHelper.rateActionLabel(
                    orderType,
                    isArabic: s.isArabic,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
          // Direct shortcut into live tracking for active orders — no need
          // to tap the whole card.
          if (!isCancelled && status != 'DELIVERED') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (isCustomSearchScreen) {
                    context.push('/order-search/${order['id']}', extra: order);
                  } else {
                    context.push('/order-tracking/${order['id']}');
                  }
                },
                icon: Icon(
                  isActivelySearching
                      ? Icons.radar_rounded
                      : Icons.location_searching_rounded,
                  size: 20,
                ),
                label: Text(
                  isActivelySearching
                      ? (s.isArabic ? 'حالة البحث عن سائق' : 'Driver Search Status')
                      : OrderTypeHelper.trackingScreenTitle(
                          orderType,
                          isArabic: s.isArabic,
                        ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }

  void _showCancelBottomSheet(
    BuildContext context,
    WidgetRef ref,
    String orderId,
    AppStrings s,
    bool isDark, {
    AppOrderType orderType = AppOrderType.standard,
  }) {
    String selectedReason = s.isArabic ? 'غيرت رأيي' : 'Change of mind';
    final customController = TextEditingController();
    bool showCustomField = false;
    bool isCancelling = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final List<String> reasons;
            if (orderType.isRide) {
              reasons = s.isArabic
                  ? ['غيرت رأيي', 'تأخر الكابتن', 'موقع الركوب أو الوجهة خاطئ', 'وجدت وسيلة أخرى', 'أخرى']
                  : ['Change of mind', 'Driver took too long', 'Wrong pickup/dropoff location', 'Found another ride', 'Other'];
            } else if (orderType.isCustomDelivery) {
              reasons = s.isArabic
                  ? ['غيرت رأيي', 'عنوان الاستلام أو التسليم خاطئ', 'لم يتم العثور على سائق', 'أخرى']
                  : ['Change of mind', 'Wrong pickup/dropoff location', 'No driver available', 'Other'];
            } else {
              reasons = s.isArabic
                  ? ['غيرت رأيي', 'نسيت إضافة منتج', 'عنوان التوصيل خاطئ', 'وقت التحضير طويل جداً', 'أخرى']
                  : ['Change of mind', 'Forgot to add item', 'Wrong delivery address', 'Prep time too long', 'Other'];
            }

            return SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom +
                    MediaQuery.paddingOf(context).bottom +
                    20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    OrderTypeHelper.cancelTitle(
                      orderType,
                      isArabic: s.isArabic,
                    ),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    orderType.isRide
                        ? (s.isArabic
                            ? 'يرجى اختيار سبب إلغاء رحلتك لمساعدتنا على التحسن:'
                            : 'Please select a reason for cancelling your ride:')
                        : (orderType.isCustomDelivery
                            ? (s.isArabic
                                ? 'يرجى اختيار سبب إلغاء التوصيل لمساعدتنا على التحسن:'
                                : 'Please select a reason for cancelling your delivery:')
                            : (s.isArabic
                                ? 'يرجى اختيار سبب إلغاء طلبك لمساعدتنا على التحسن:'
                                : 'Please select a reason for cancelling your order:')),
                    style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.grey.shade600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  RadioGroup<String>(
                    groupValue: selectedReason,
                    onChanged: (val) {
                      if (isCancelling || val == null) return;
                      setModalState(() {
                        selectedReason = val;
                        showCustomField = val == (s.isArabic ? 'أخرى' : 'Other');
                      });
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: reasons.map((r) {
                        final isSelected = selectedReason == r;
                        return RadioListTile<String>(
                          title: Text(
                            r,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.normal,
                            ),
                          ),
                          value: r,
                          enabled: !isCancelling,
                          activeColor: Colors.red,
                          contentPadding: EdgeInsets.zero,
                        );
                      }).toList(),
                    ),
                  ),
                  if (showCustomField) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: customController,
                      enabled: !isCancelling,
                      decoration: InputDecoration(
                        hintText: s.isArabic ? 'اكتب سبب الإلغاء هنا...' : 'Enter cancellation reason here...',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.red),
                        ),
                      ),
                      maxLines: 2,
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isCancelling ? null : () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: Text(s.cancel),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isCancelling
                              ? null
                              : () async {
                                  final finalReason = showCustomField ? customController.text : selectedReason;
                                  
                                  setModalState(() {
                                    isCancelling = true;
                                  });

                                  final success = await ref.read(ordersProvider.notifier).cancelOrder(orderId, finalReason);

                                  if (context.mounted) {
                                    Navigator.pop(context);

                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(success
                                            ? (orderType.isRide
                                                ? (s.isArabic ? 'تم إلغاء الرحلة بنجاح!' : 'Ride cancelled successfully!')
                                                : (orderType.isCustomDelivery
                                                    ? (s.isArabic ? 'تم إلغاء التوصيل بنجاح!' : 'Delivery cancelled successfully!')
                                                    : (s.isArabic ? 'تم إلغاء الطلب بنجاح!' : 'Order cancelled successfully!')))
                                            : (orderType.isRide
                                                ? (s.isArabic ? 'فشل إلغاء الرحلة!' : 'Failed to cancel ride!')
                                                : (orderType.isCustomDelivery
                                                    ? (s.isArabic ? 'فشل إلغاء التوصيل!' : 'Failed to cancel delivery!')
                                                    : (s.isArabic ? 'فشل إلغاء الطلب!' : 'Failed to cancel order!')))),
                                        backgroundColor: success ? Colors.green : Colors.red,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                    );
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                          child: isCancelling
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                                )
                              : Text(s.isArabic ? 'تأكيد الإلغاء' : 'Confirm Cancel'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(customController.dispose);
  }
}
