// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'paginated_partner_requests_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaginatedPartnerRequestsResponseDto
    extends PaginatedPartnerRequestsResponseDto {
  @override
  final BuiltList<PartnerRequestItemDto> items;
  @override
  final num total;
  @override
  final num pendingCount;
  @override
  final num page;
  @override
  final num limit;
  @override
  final num totalPages;

  factory _$PaginatedPartnerRequestsResponseDto([
    void Function(PaginatedPartnerRequestsResponseDtoBuilder)? updates,
  ]) =>
      (PaginatedPartnerRequestsResponseDtoBuilder()..update(updates))._build();

  _$PaginatedPartnerRequestsResponseDto._({
    required this.items,
    required this.total,
    required this.pendingCount,
    required this.page,
    required this.limit,
    required this.totalPages,
  }) : super._();
  @override
  PaginatedPartnerRequestsResponseDto rebuild(
    void Function(PaginatedPartnerRequestsResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  PaginatedPartnerRequestsResponseDtoBuilder toBuilder() =>
      PaginatedPartnerRequestsResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaginatedPartnerRequestsResponseDto &&
        items == other.items &&
        total == other.total &&
        pendingCount == other.pendingCount &&
        page == other.page &&
        limit == other.limit &&
        totalPages == other.totalPages;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, items.hashCode);
    _$hash = $jc(_$hash, total.hashCode);
    _$hash = $jc(_$hash, pendingCount.hashCode);
    _$hash = $jc(_$hash, page.hashCode);
    _$hash = $jc(_$hash, limit.hashCode);
    _$hash = $jc(_$hash, totalPages.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaginatedPartnerRequestsResponseDto')
          ..add('items', items)
          ..add('total', total)
          ..add('pendingCount', pendingCount)
          ..add('page', page)
          ..add('limit', limit)
          ..add('totalPages', totalPages))
        .toString();
  }
}

class PaginatedPartnerRequestsResponseDtoBuilder
    implements
        Builder<
          PaginatedPartnerRequestsResponseDto,
          PaginatedPartnerRequestsResponseDtoBuilder
        > {
  _$PaginatedPartnerRequestsResponseDto? _$v;

  ListBuilder<PartnerRequestItemDto>? _items;
  ListBuilder<PartnerRequestItemDto> get items =>
      _$this._items ??= ListBuilder<PartnerRequestItemDto>();
  set items(ListBuilder<PartnerRequestItemDto>? items) => _$this._items = items;

  num? _total;
  num? get total => _$this._total;
  set total(num? total) => _$this._total = total;

  num? _pendingCount;
  num? get pendingCount => _$this._pendingCount;
  set pendingCount(num? pendingCount) => _$this._pendingCount = pendingCount;

  num? _page;
  num? get page => _$this._page;
  set page(num? page) => _$this._page = page;

  num? _limit;
  num? get limit => _$this._limit;
  set limit(num? limit) => _$this._limit = limit;

  num? _totalPages;
  num? get totalPages => _$this._totalPages;
  set totalPages(num? totalPages) => _$this._totalPages = totalPages;

  PaginatedPartnerRequestsResponseDtoBuilder() {
    PaginatedPartnerRequestsResponseDto._defaults(this);
  }

  PaginatedPartnerRequestsResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _items = $v.items.toBuilder();
      _total = $v.total;
      _pendingCount = $v.pendingCount;
      _page = $v.page;
      _limit = $v.limit;
      _totalPages = $v.totalPages;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaginatedPartnerRequestsResponseDto other) {
    _$v = other as _$PaginatedPartnerRequestsResponseDto;
  }

  @override
  void update(
    void Function(PaginatedPartnerRequestsResponseDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  PaginatedPartnerRequestsResponseDto build() => _build();

  _$PaginatedPartnerRequestsResponseDto _build() {
    _$PaginatedPartnerRequestsResponseDto _$result;
    try {
      _$result =
          _$v ??
          _$PaginatedPartnerRequestsResponseDto._(
            items: items.build(),
            total: BuiltValueNullFieldError.checkNotNull(
              total,
              r'PaginatedPartnerRequestsResponseDto',
              'total',
            ),
            pendingCount: BuiltValueNullFieldError.checkNotNull(
              pendingCount,
              r'PaginatedPartnerRequestsResponseDto',
              'pendingCount',
            ),
            page: BuiltValueNullFieldError.checkNotNull(
              page,
              r'PaginatedPartnerRequestsResponseDto',
              'page',
            ),
            limit: BuiltValueNullFieldError.checkNotNull(
              limit,
              r'PaginatedPartnerRequestsResponseDto',
              'limit',
            ),
            totalPages: BuiltValueNullFieldError.checkNotNull(
              totalPages,
              r'PaginatedPartnerRequestsResponseDto',
              'totalPages',
            ),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'items';
        items.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'PaginatedPartnerRequestsResponseDto',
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
