// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'replace_vendor_order_item_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ReplaceVendorOrderItemDto extends ReplaceVendorOrderItemDto {
  @override
  final String orderItemId;
  @override
  final AddVendorOrderItemDto replacement;

  factory _$ReplaceVendorOrderItemDto([
    void Function(ReplaceVendorOrderItemDtoBuilder)? updates,
  ]) => (ReplaceVendorOrderItemDtoBuilder()..update(updates))._build();

  _$ReplaceVendorOrderItemDto._({
    required this.orderItemId,
    required this.replacement,
  }) : super._();
  @override
  ReplaceVendorOrderItemDto rebuild(
    void Function(ReplaceVendorOrderItemDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  ReplaceVendorOrderItemDtoBuilder toBuilder() =>
      ReplaceVendorOrderItemDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ReplaceVendorOrderItemDto &&
        orderItemId == other.orderItemId &&
        replacement == other.replacement;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, orderItemId.hashCode);
    _$hash = $jc(_$hash, replacement.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ReplaceVendorOrderItemDto')
          ..add('orderItemId', orderItemId)
          ..add('replacement', replacement))
        .toString();
  }
}

class ReplaceVendorOrderItemDtoBuilder
    implements
        Builder<ReplaceVendorOrderItemDto, ReplaceVendorOrderItemDtoBuilder> {
  _$ReplaceVendorOrderItemDto? _$v;

  String? _orderItemId;
  String? get orderItemId => _$this._orderItemId;
  set orderItemId(String? orderItemId) => _$this._orderItemId = orderItemId;

  AddVendorOrderItemDtoBuilder? _replacement;
  AddVendorOrderItemDtoBuilder get replacement =>
      _$this._replacement ??= AddVendorOrderItemDtoBuilder();
  set replacement(AddVendorOrderItemDtoBuilder? replacement) =>
      _$this._replacement = replacement;

  ReplaceVendorOrderItemDtoBuilder() {
    ReplaceVendorOrderItemDto._defaults(this);
  }

  ReplaceVendorOrderItemDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _orderItemId = $v.orderItemId;
      _replacement = $v.replacement.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ReplaceVendorOrderItemDto other) {
    _$v = other as _$ReplaceVendorOrderItemDto;
  }

  @override
  void update(void Function(ReplaceVendorOrderItemDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ReplaceVendorOrderItemDto build() => _build();

  _$ReplaceVendorOrderItemDto _build() {
    _$ReplaceVendorOrderItemDto _$result;
    try {
      _$result =
          _$v ??
          _$ReplaceVendorOrderItemDto._(
            orderItemId: BuiltValueNullFieldError.checkNotNull(
              orderItemId,
              r'ReplaceVendorOrderItemDto',
              'orderItemId',
            ),
            replacement: replacement.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'replacement';
        replacement.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'ReplaceVendorOrderItemDto',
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
