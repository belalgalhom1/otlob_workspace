import 'dart:async';
import 'package:api/api.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers.dart';

class SharedNotificationsState {
  final List<NotificationItemDto> notifications;
  final int unreadCount;
  final bool unreadOnly;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? error;

  const SharedNotificationsState({
    this.notifications = const [],
    this.unreadCount = 0,
    this.unreadOnly = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 1,
    this.error,
  });

  static const _sentinel = Object();

  SharedNotificationsState copyWith({
    List<NotificationItemDto>? notifications,
    int? unreadCount,
    bool? unreadOnly,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    Object? error = _sentinel,
  }) {
    return SharedNotificationsState(
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      error: identical(error, _sentinel) ? this.error : error as String?,
    );
  }
}

class SharedNotificationsNotifier extends Notifier<SharedNotificationsState> {
  static const int _pageSize = 20;

  StreamSubscription? _newSub;
  StreamSubscription? _readSub;
  StreamSubscription? _connectSub;
  Timer? _realtimeDebounce;
  bool _disposed = false;
  int _fetchEpoch = 0;

  @override
  SharedNotificationsState build() {
    _disposed = false;
    Future.microtask(() async {
      final tokenService = ref.read(tokenServiceProvider);
      if (await tokenService.hasSession()) {
        await _fetchPage(1);
      }
    });

    final socket = ref.read(coreSocketServiceProvider);
    _newSub = socket.onEvent(SocketEvent.notificationNew).listen((_) {
      _scheduleRealtimeRefresh();
    });
    _readSub = socket.onEvent(SocketEvent.notificationRead).listen((_) {
      _scheduleRealtimeRefresh();
    });
    _connectSub = socket.onConnect.listen((_) {
      _scheduleRealtimeRefresh();
    });

    ref.onDispose(() {
      _disposed = true;
      _realtimeDebounce?.cancel();
      _newSub?.cancel();
      _readSub?.cancel();
      _connectSub?.cancel();
    });

    return const SharedNotificationsState();
  }

  void _scheduleRealtimeRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 250), () async {
      if (_disposed) return;
      final tokenService = ref.read(tokenServiceProvider);
      if (await tokenService.hasSession()) {
        await _fetchPage(1);
      }
    });
  }

  void reset() {
    _realtimeDebounce?.cancel();
    _fetchEpoch++;
    state = const SharedNotificationsState();
  }

  Future<void> refresh() => _fetchPage(1);

  Future<void> setUnreadOnly(bool unreadOnly) async {
    if (state.unreadOnly == unreadOnly &&
        (state.notifications.isNotEmpty || state.isLoading)) {
      return;
    }
    state = state.copyWith(unreadOnly: unreadOnly, page: 1, error: null);
    await _fetchPage(1);
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    await _fetchPage(state.page + 1);
  }

  Future<void> _fetchPage(int page) async {
    final tokenService = ref.read(tokenServiceProvider);
    if (!await tokenService.hasSession()) {
      state = state.copyWith(
        notifications: const [],
        unreadCount: 0,
        isLoading: false,
        isLoadingMore: false,
        hasMore: false,
        page: 1,
        error: null,
      );
      return;
    }

    final epoch = ++_fetchEpoch;
    final unreadOnly = state.unreadOnly;

    if (page == 1) {
      state = state.copyWith(isLoading: true, error: null);
    } else {
      state = state.copyWith(isLoadingMore: true, error: null);
    }

    try {
      final repo = ref.read(sharedNotificationsRepositoryProvider);
      final res = await repo.listPage(
        page: page,
        limit: _pageSize,
        unreadOnly: unreadOnly ? true : null,
      );
      if (_disposed || epoch != _fetchEpoch) return;

      final fetched = res.notifications.toList();
      final totalPages = res.totalPages.toInt();
      final merged = page == 1
          ? fetched
          : [
              ...state.notifications,
              ...fetched.where(
                (item) => !state.notifications.any((e) => e.id == item.id),
              ),
            ];

      state = state.copyWith(
        notifications: merged,
        unreadCount: res.unreadCount.toInt(),
        isLoading: false,
        isLoadingMore: false,
        hasMore: page < totalPages,
        page: page,
        error: null,
      );
    } catch (e) {
      if (_disposed || epoch != _fetchEpoch) return;
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: ApiErrorMapper.fromError(e),
      );
    }
  }

  Future<void> markAsRead(String id) async {
    final previous = state;
    final idx = state.notifications.indexWhere((n) => n.id == id);
    final wasUnread = idx >= 0 && !state.notifications[idx].isRead;

    if (idx >= 0 && wasUnread) {
      final updated = List<NotificationItemDto>.from(state.notifications);
      if (state.unreadOnly) {
        updated.removeAt(idx);
      } else {
        updated[idx] = updated[idx].rebuild((b) => b..isRead = true);
      }
      state = state.copyWith(
        notifications: updated,
        unreadCount: (state.unreadCount - 1).clamp(0, 999999),
      );
    }

    try {
      await ref.read(sharedNotificationsRepositoryProvider).markOneRead(id);
      if (_disposed) return;
      unawaited(ref.read(sharedInboxCountsProvider.notifier).refresh());
    } catch (e) {
      debugPrint('Failed to mark notification read: $e');
      if (!_disposed) {
        state = previous;
      }
      rethrow;
    }
  }

  Future<void> markAllAsRead() async {
    final previous = state;
    final updated = state.unreadOnly
        ? <NotificationItemDto>[]
        : state.notifications
            .map((n) => n.isRead ? n : n.rebuild((b) => b..isRead = true))
            .toList();
    state = state.copyWith(notifications: updated, unreadCount: 0);

    try {
      await ref.read(sharedNotificationsRepositoryProvider).markRead();
      if (_disposed) return;
      unawaited(ref.read(sharedInboxCountsProvider.notifier).refresh());
    } catch (e) {
      debugPrint('Failed to mark all notifications read: $e');
      if (!_disposed) {
        state = previous;
      }
      rethrow;
    }
  }

  Future<void> deleteNotification(String id) async {
    final previous = state;
    final idx = state.notifications.indexWhere((n) => n.id == id);
    final wasUnread = idx >= 0 && !state.notifications[idx].isRead;
    final updated = state.notifications.where((n) => n.id != id).toList();
    state = state.copyWith(
      notifications: updated,
      unreadCount: wasUnread
          ? (state.unreadCount - 1).clamp(0, 999999)
          : state.unreadCount,
    );

    try {
      await ref.read(sharedNotificationsRepositoryProvider).deleteOne(id);
      if (_disposed) return;
      unawaited(ref.read(sharedInboxCountsProvider.notifier).refresh());
    } catch (e) {
      debugPrint('Failed to delete notification: $e');
      if (!_disposed) {
        state = previous;
      }
      rethrow;
    }
  }

  Future<void> deleteAllRead() async {
    final previous = state;
    final updated = state.notifications.where((n) => !n.isRead).toList();
    state = state.copyWith(notifications: updated);

    try {
      await ref.read(sharedNotificationsRepositoryProvider).deleteAllRead();
      if (_disposed) return;
      unawaited(ref.read(sharedInboxCountsProvider.notifier).refresh());
    } catch (e) {
      debugPrint('Failed to delete read notifications: $e');
      if (!_disposed) {
        state = previous;
      }
      rethrow;
    }
  }

  Future<void> clearAll() async {
    final previous = state;
    state = state.copyWith(
      notifications: const [],
      unreadCount: 0,
      hasMore: false,
      page: 1,
    );

    try {
      await ref.read(sharedNotificationsRepositoryProvider).deleteAll();
      if (_disposed) return;
      unawaited(ref.read(sharedInboxCountsProvider.notifier).refresh());
    } catch (e) {
      debugPrint('Failed to clear all notifications: $e');
      if (!_disposed) {
        state = previous;
      }
      rethrow;
    }
  }
}

final sharedNotificationsProvider =
    NotifierProvider<SharedNotificationsNotifier, SharedNotificationsState>(() {
  return SharedNotificationsNotifier();
});
