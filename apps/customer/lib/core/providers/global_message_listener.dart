import 'dart:async';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../services/socket_service.dart';
import '../services/navigation_service.dart';
import '../services/token_service.dart';
import '../../features/auth/presentation/providers/auth_controller.dart';
import '../../features/chat/presentation/widgets/order_offer_bottom_sheet.dart';

part 'global_message_listener.g.dart';

@Riverpod(keepAlive: true)
class GlobalMessageListener extends _$GlobalMessageListener {
  String? _lastShownOfferId;
  StreamSubscription<dynamic>? _chatSub;

  @override
  void build() {
    ref.onDispose(() {
      _chatSub?.cancel();
      _chatSub = null;
    });

    final authStatus = ref.watch(authControllerProvider);

    if (authStatus == AuthStatus.authenticated) {
      _init();
    } else {
      _disconnect();
    }

    return;
  }

  void _disconnect() {
    _lastShownOfferId = null;
    _chatSub?.cancel();
    _chatSub = null;
    ref.read(socketServiceProvider).disconnect();
  }

  Future<void> _init() async {
    final socket = ref.read(socketServiceProvider);
    final tokenService = ref.read(tokenServiceProvider);
    final accessToken = await tokenService.getAccessToken();
    if (!ref.mounted) return;

    if (accessToken != null) {
      await socket.initSocket(accessToken);
      if (!ref.mounted) return;

      _chatSub?.cancel();
      _chatSub = socket.onEvent('chat.message').listen((data) {
        if (!ref.mounted || data is! Map) return;
        _handleIncomingMessage(Map<String, dynamic>.from(data));
      });
    }
  }

  void _handleIncomingMessage(Map<String, dynamic> data) {
    final metadata = data['metadata'];
    if (metadata is! Map) return;

    if (metadata['type'] == 'OFFER') {
      if (metadata['redeemedOrderId'] != null || metadata['redeemedAt'] != null) {
        return;
      }

      final offerId = (data['messageId'] ?? data['id'])?.toString();
      if (offerId == null || offerId.isEmpty || offerId == _lastShownOfferId) {
        return;
      }

      final rawItems = metadata['items'] is List
          ? (metadata['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : null;
      final rawProduct = metadata['product'];
      if (rawProduct is! Map && (rawItems == null || rawItems.isEmpty)) return;
      final product = rawProduct is Map
          ? Map<String, dynamic>.from(rawProduct)
          : Map<String, dynamic>.from(rawItems!.first);

      final resolvedVendorId =
          (metadata['vendorId'] ?? data['vendorId'])?.toString().trim() ?? '';
      if (resolvedVendorId.isEmpty) return;

      final resolvedVendorName =
          (metadata['vendorName'] ?? data['senderName'] ?? 'Vendor')
              .toString()
              .trim();

      _lastShownOfferId = offerId;

      // Show popup globally
      final navigation = ref.read(navigationServiceProvider);
      final context = navigation.navigatorKey.currentContext;

      if (context != null) {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (context) => OrderOfferBottomSheet(
            product: {
              ...product,
              if (metadata['isCustomTotal'] == true) 'isCustomTotal': true,
              'offerMessageId': offerId,
            },
            items: rawItems,
            notes: metadata['notes']?.toString(),
            vendorId: resolvedVendorId,
            vendorName: resolvedVendorName,
          ),
        );
      }
    }
  }
}
