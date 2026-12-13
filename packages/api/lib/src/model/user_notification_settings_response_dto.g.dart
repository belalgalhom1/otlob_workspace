// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_notification_settings_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$UserNotificationSettingsResponseDto
    extends UserNotificationSettingsResponseDto {
  @override
  final String? id;
  @override
  final String? userId;
  @override
  final bool pushEnabled;
  @override
  final bool orderUpdates;
  @override
  final bool chatMessages;
  @override
  final bool promotions;
  @override
  final bool system;
  @override
  final bool ticketUpdates;
  @override
  final bool paymentUpdates;
  @override
  final DateTime? updatedAt;

  factory _$UserNotificationSettingsResponseDto([
    void Function(UserNotificationSettingsResponseDtoBuilder)? updates,
  ]) =>
      (UserNotificationSettingsResponseDtoBuilder()..update(updates))._build();

  _$UserNotificationSettingsResponseDto._({
    this.id,
    this.userId,
    required this.pushEnabled,
    required this.orderUpdates,
    required this.chatMessages,
    required this.promotions,
    required this.system,
    required this.ticketUpdates,
    required this.paymentUpdates,
    this.updatedAt,
  }) : super._();
  @override
  UserNotificationSettingsResponseDto rebuild(
    void Function(UserNotificationSettingsResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  UserNotificationSettingsResponseDtoBuilder toBuilder() =>
      UserNotificationSettingsResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is UserNotificationSettingsResponseDto &&
        id == other.id &&
        userId == other.userId &&
        pushEnabled == other.pushEnabled &&
        orderUpdates == other.orderUpdates &&
        chatMessages == other.chatMessages &&
        promotions == other.promotions &&
        system == other.system &&
        ticketUpdates == other.ticketUpdates &&
        paymentUpdates == other.paymentUpdates &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, userId.hashCode);
    _$hash = $jc(_$hash, pushEnabled.hashCode);
    _$hash = $jc(_$hash, orderUpdates.hashCode);
    _$hash = $jc(_$hash, chatMessages.hashCode);
    _$hash = $jc(_$hash, promotions.hashCode);
    _$hash = $jc(_$hash, system.hashCode);
    _$hash = $jc(_$hash, ticketUpdates.hashCode);
    _$hash = $jc(_$hash, paymentUpdates.hashCode);
    _$hash = $jc(_$hash, updatedAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'UserNotificationSettingsResponseDto')
          ..add('id', id)
          ..add('userId', userId)
          ..add('pushEnabled', pushEnabled)
          ..add('orderUpdates', orderUpdates)
          ..add('chatMessages', chatMessages)
          ..add('promotions', promotions)
          ..add('system', system)
          ..add('ticketUpdates', ticketUpdates)
          ..add('paymentUpdates', paymentUpdates)
          ..add('updatedAt', updatedAt))
        .toString();
  }
}

class UserNotificationSettingsResponseDtoBuilder
    implements
        Builder<
          UserNotificationSettingsResponseDto,
          UserNotificationSettingsResponseDtoBuilder
        > {
  _$UserNotificationSettingsResponseDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _userId;
  String? get userId => _$this._userId;
  set userId(String? userId) => _$this._userId = userId;

  bool? _pushEnabled;
  bool? get pushEnabled => _$this._pushEnabled;
  set pushEnabled(bool? pushEnabled) => _$this._pushEnabled = pushEnabled;

  bool? _orderUpdates;
  bool? get orderUpdates => _$this._orderUpdates;
  set orderUpdates(bool? orderUpdates) => _$this._orderUpdates = orderUpdates;

  bool? _chatMessages;
  bool? get chatMessages => _$this._chatMessages;
  set chatMessages(bool? chatMessages) => _$this._chatMessages = chatMessages;

  bool? _promotions;
  bool? get promotions => _$this._promotions;
  set promotions(bool? promotions) => _$this._promotions = promotions;

  bool? _system;
  bool? get system => _$this._system;
  set system(bool? system) => _$this._system = system;

  bool? _ticketUpdates;
  bool? get ticketUpdates => _$this._ticketUpdates;
  set ticketUpdates(bool? ticketUpdates) =>
      _$this._ticketUpdates = ticketUpdates;

  bool? _paymentUpdates;
  bool? get paymentUpdates => _$this._paymentUpdates;
  set paymentUpdates(bool? paymentUpdates) =>
      _$this._paymentUpdates = paymentUpdates;

  DateTime? _updatedAt;
  DateTime? get updatedAt => _$this._updatedAt;
  set updatedAt(DateTime? updatedAt) => _$this._updatedAt = updatedAt;

  UserNotificationSettingsResponseDtoBuilder() {
    UserNotificationSettingsResponseDto._defaults(this);
  }

  UserNotificationSettingsResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _userId = $v.userId;
      _pushEnabled = $v.pushEnabled;
      _orderUpdates = $v.orderUpdates;
      _chatMessages = $v.chatMessages;
      _promotions = $v.promotions;
      _system = $v.system;
      _ticketUpdates = $v.ticketUpdates;
      _paymentUpdates = $v.paymentUpdates;
      _updatedAt = $v.updatedAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(UserNotificationSettingsResponseDto other) {
    _$v = other as _$UserNotificationSettingsResponseDto;
  }

  @override
  void update(
    void Function(UserNotificationSettingsResponseDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  UserNotificationSettingsResponseDto build() => _build();

  _$UserNotificationSettingsResponseDto _build() {
    final _$result =
        _$v ??
        _$UserNotificationSettingsResponseDto._(
          id: id,
          userId: userId,
          pushEnabled: BuiltValueNullFieldError.checkNotNull(
            pushEnabled,
            r'UserNotificationSettingsResponseDto',
            'pushEnabled',
          ),
          orderUpdates: BuiltValueNullFieldError.checkNotNull(
            orderUpdates,
            r'UserNotificationSettingsResponseDto',
            'orderUpdates',
          ),
          chatMessages: BuiltValueNullFieldError.checkNotNull(
            chatMessages,
            r'UserNotificationSettingsResponseDto',
            'chatMessages',
          ),
          promotions: BuiltValueNullFieldError.checkNotNull(
            promotions,
            r'UserNotificationSettingsResponseDto',
            'promotions',
          ),
          system: BuiltValueNullFieldError.checkNotNull(
            system,
            r'UserNotificationSettingsResponseDto',
            'system',
          ),
          ticketUpdates: BuiltValueNullFieldError.checkNotNull(
            ticketUpdates,
            r'UserNotificationSettingsResponseDto',
            'ticketUpdates',
          ),
          paymentUpdates: BuiltValueNullFieldError.checkNotNull(
            paymentUpdates,
            r'UserNotificationSettingsResponseDto',
            'paymentUpdates',
          ),
          updatedAt: updatedAt,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
