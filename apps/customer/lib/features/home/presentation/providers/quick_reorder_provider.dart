import 'package:data/data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_controller.dart';

/// Fetches the authenticated customer's frequently ordered, currently available
/// items from `GET /orders/my/quick-reorder` for the Home Screen "اطلب مجدداً"
/// (Quick Reorder) horizontal strip.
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
    return await repo.getQuickReorderItems(limit: 12);
  } catch (e) {
    debugPrint('QuickReorderProvider error: $e');
    return const <QuickReorderItem>[];
  }
});
