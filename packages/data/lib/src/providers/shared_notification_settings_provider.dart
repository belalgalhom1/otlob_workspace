import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:api/api.dart';
import 'package:core/core.dart';
import '../../providers.dart';

part 'shared_notification_settings_provider.g.dart';

@riverpod
class SharedNotificationSettings extends _$SharedNotificationSettings {
  int _mutationEpoch = 0;

  @override
  AsyncValue<dynamic> build() {
    Future.microtask(() => fetchSettings());
    return const AsyncValue.loading();
  }

  Future<void> fetchSettings() async {
    final epoch = _mutationEpoch;
    if (!state.hasValue) {
      state = const AsyncValue.loading();
    }
    try {
      final repository = ref.read(sharedUserRepositoryProvider);
      final response = await repository.getNotificationSettings();
      if (!ref.mounted || epoch != _mutationEpoch) return;
      state = AsyncValue.data(response);
    } catch (e, st) {
      if (!ref.mounted || epoch != _mutationEpoch) return;
      if (!state.hasValue) {
        state = AsyncValue.error(e, st);
      }
    }
  }

  Future<void> updateNotificationSetting({
    bool? pushEnabled,
    bool? orderUpdates,
    bool? chatMessages,
    bool? promotions,
    bool? system,
    bool? ticketUpdates,
  }) async {
    final epoch = ++_mutationEpoch;
    final prev = state;
    final current = asDto(prev.value);
    if (current != null) {
      final optimistic = current.rebuild((b) {
        if (pushEnabled != null) b.pushEnabled = pushEnabled;
        if (orderUpdates != null) b.orderUpdates = orderUpdates;
        if (chatMessages != null) b.chatMessages = chatMessages;
        if (promotions != null) b.promotions = promotions;
        if (system != null) b.system = system;
        if (ticketUpdates != null) b.ticketUpdates = ticketUpdates;
      });
      state = AsyncValue.data(optimistic);
    }

    try {
      final repository = ref.read(sharedUserRepositoryProvider);
      final dto = UpdateNotificationSettingsDto((b) {
        if (pushEnabled != null) b.pushEnabled = pushEnabled;
        if (orderUpdates != null) b.orderUpdates = orderUpdates;
        if (chatMessages != null) b.chatMessages = chatMessages;
        if (promotions != null) b.promotions = promotions;
        if (system != null) b.system = system;
        if (ticketUpdates != null) b.ticketUpdates = ticketUpdates;
      });
      final updated = await repository.updateNotificationSettings(dto);
      if (!ref.mounted || epoch != _mutationEpoch) return;
      state = AsyncValue.data(updated);
    } catch (e) {
      if (ref.mounted && epoch == _mutationEpoch && prev.hasValue) {
        state = prev;
      }
      throw ApiErrorMapper.fromError(e);
    }
  }

  /// Normalizes both generated [UserNotificationSettingsResponseDto] values and
  /// test/legacy map fixtures into a unified flag reader.
  static UserNotificationSettingsResponseDto? asDto(dynamic raw) {
    if (raw is UserNotificationSettingsResponseDto) return raw;
    dynamic inner = raw;
    if (inner is Map && inner.containsKey('data') && inner['data'] is Map) {
      inner = inner['data'];
    }
    if (inner is Map) {
      return UserNotificationSettingsResponseDto((b) => b
        ..pushEnabled = inner['pushEnabled'] != false
        ..orderUpdates = inner['orderUpdates'] != false
        ..chatMessages = inner['chatMessages'] != false
        ..promotions = inner['promotions'] != false
        ..system = inner['system'] != false
        ..ticketUpdates = inner['ticketUpdates'] != false);
    }
    return null;
  }
}
