import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_controller.dart';
import 'home_controller.dart';

/// Fetches the authenticated customer's frequently ordered, currently available
/// items from `GET /orders/my/quick-reorder` for the Home Screen "اطلب مجدداً"
/// (Quick Reorder) horizontal strip, restricted to vendors in the customer's
/// current zone.
///
/// Returns an empty list for unauthenticated guests or on transient failures
/// so the Home Screen never breaks or shows empty clutter.
final quickReorderProvider = FutureProvider<List<QuickReorderItem>>((
  ref,
) async {
  final authStatus = ref.watch(authControllerProvider);
  if (authStatus != AuthStatus.authenticated) {
    return const <QuickReorderItem>[];
  }
  try {
    final repo = ref.read(customerOrderRepositoryProvider);
    final items = await repo.getQuickReorderItems(limit: 12);

    if (ref.exists(homeControllerProvider)) {
      final homeVendors = ref.watch(homeControllerProvider).value?.products;
      if (homeVendors != null) {
        final inZoneIds = homeVendors
            .map((v) => v['id']?.toString().trim() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
        return items
            .where((item) => inZoneIds.contains(item.vendorId.trim()))
            .toList();
      }
    }
    return items;
  } catch (e) {
    debugPrint('QuickReorderProvider error: $e');
    return const <QuickReorderItem>[];
  }
});
