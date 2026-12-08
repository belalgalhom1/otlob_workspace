// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'paginated_notifications_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaginatedNotificationsResponseDto
    extends PaginatedNotificationsResponseDto {
  @override
  final BuiltList<NotificationItemDto> notifications;
  @override
  final num total;
  @override
  final num page;
  @override
  final num limit;
  @override
  final num totalPages;
  @override
  final num unreadCount;

  factory _$PaginatedNotificationsResponseDto([
    void Function(PaginatedNotificationsResponseDtoBuilder)? updates,
  ]) => (PaginatedNotificationsResponseDtoBuilder()..update(updates))._build();

  _$PaginatedNotificationsResponseDto._({
    required this.notifications,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
    required this.unreadCount,
  }) : super._();
  @override
  PaginatedNotificationsResponseDto rebuild(
    void Function(PaginatedNotificationsResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  PaginatedNotificationsResponseDtoBuilder toBuilder() =>
      PaginatedNotificationsResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaginatedNotificationsResponseDto &&
        notifications == other.notifications &&
        total == other.total &&
        page == other.page &&
        limit == other.limit &&
        totalPages == other.totalPages &&
        unreadCount == other.unreadCount;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, notifications.hashCode);
    _$hash = $jc(_$hash, total.hashCode);
    _$hash = $jc(_$hash, page.hashCode);
    _$hash = $jc(_$hash, limit.hashCode);
    _$hash = $jc(_$hash, totalPages.hashCode);
    _$hash = $jc(_$hash, unreadCount.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaginatedNotificationsResponseDto')
          ..add('notifications', notifications)
          ..add('total', total)
          ..add('page', page)
          ..add('limit', limit)
          ..add('totalPages', totalPages)
          ..add('unreadCount', unreadCount))
        .toString();
  }
}

class PaginatedNotificationsResponseDtoBuilder
    implements
        Builder<
          PaginatedNotificationsResponseDto,
          PaginatedNotificationsResponseDtoBuilder
        > {
  _$PaginatedNotificationsResponseDto? _$v;

  ListBuilder<NotificationItemDto>? _notifications;
  ListBuilder<NotificationItemDto> get notifications =>
      _$this._notifications ??= ListBuilder<NotificationItemDto>();
  set notifications(ListBuilder<NotificationItemDto>? notifications) =>
      _$this._notifications = notifications;

  num? _total;
  num? get total => _$this._total;
  set total(num? total) => _$this._total = total;

  num? _page;
  num? get page => _$this._page;
  set page(num? page) => _$this._page = page;

  num? _limit;
  num? get limit => _$this._limit;
  set limit(num? limit) => _$this._limit = limit;

  num? _totalPages;
  num? get totalPages => _$this._totalPages;
  set totalPages(num? totalPages) => _$this._totalPages = totalPages;

  num? _unreadCount;
  num? get unreadCount => _$this._unreadCount;
  set unreadCount(num? unreadCount) => _$this._unreadCount = unreadCount;

  PaginatedNotificationsResponseDtoBuilder() {
    PaginatedNotificationsResponseDto._defaults(this);
  }

  PaginatedNotificationsResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _notifications = $v.notifications.toBuilder();
      _total = $v.total;
      _page = $v.page;
      _limit = $v.limit;
      _totalPages = $v.totalPages;
      _unreadCount = $v.unreadCount;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaginatedNotificationsResponseDto other) {
    _$v = other as _$PaginatedNotificationsResponseDto;
  }

  @override
  void update(
    void Function(PaginatedNotificationsResponseDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  PaginatedNotificationsResponseDto build() => _build();

  _$PaginatedNotificationsResponseDto _build() {
    _$PaginatedNotificationsResponseDto _$result;
    try {
      _$result =
          _$v ??
          _$PaginatedNotificationsResponseDto._(
            notifications: notifications.build(),
            total: BuiltValueNullFieldError.checkNotNull(
              total,
              r'PaginatedNotificationsResponseDto',
              'total',
            ),
            page: BuiltValueNullFieldError.checkNotNull(
              page,
              r'PaginatedNotificationsResponseDto',
              'page',
            ),
            limit: BuiltValueNullFieldError.checkNotNull(
              limit,
              r'PaginatedNotificationsResponseDto',
              'limit',
            ),
            totalPages: BuiltValueNullFieldError.checkNotNull(
              totalPages,
              r'PaginatedNotificationsResponseDto',
              'totalPages',
            ),
            unreadCount: BuiltValueNullFieldError.checkNotNull(
              unreadCount,
              r'PaginatedNotificationsResponseDto',
              'unreadCount',
            ),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'notifications';
        notifications.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'PaginatedNotificationsResponseDto',
          _$failedField,
          e.toString(),
        );
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
