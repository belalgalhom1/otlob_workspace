// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'update_order_item_quantity_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$UpdateOrderItemQuantityDto extends UpdateOrderItemQuantityDto {
  @override
  final String orderItemId;
  @override
  final num quantity;

  factory _$UpdateOrderItemQuantityDto([
    void Function(UpdateOrderItemQuantityDtoBuilder)? updates,
  ]) => (UpdateOrderItemQuantityDtoBuilder()..update(updates))._build();

  _$UpdateOrderItemQuantityDto._({
    required this.orderItemId,
    required this.quantity,
  }) : super._();
  @override
  UpdateOrderItemQuantityDto rebuild(
    void Function(UpdateOrderItemQuantityDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  UpdateOrderItemQuantityDtoBuilder toBuilder() =>
      UpdateOrderItemQuantityDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is UpdateOrderItemQuantityDto &&
        orderItemId == other.orderItemId &&
        quantity == other.quantity;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, orderItemId.hashCode);
    _$hash = $jc(_$hash, quantity.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'UpdateOrderItemQuantityDto')
          ..add('orderItemId', orderItemId)
          ..add('quantity', quantity))
        .toString();
  }
}

class UpdateOrderItemQuantityDtoBuilder
    implements
        Builder<UpdateOrderItemQuantityDto, UpdateOrderItemQuantityDtoBuilder> {
  _$UpdateOrderItemQuantityDto? _$v;

  String? _orderItemId;
  String? get orderItemId => _$this._orderItemId;
  set orderItemId(String? orderItemId) => _$this._orderItemId = orderItemId;

  num? _quantity;
  num? get quantity => _$this._quantity;
  set quantity(num? quantity) => _$this._quantity = quantity;

  UpdateOrderItemQuantityDtoBuilder() {
    UpdateOrderItemQuantityDto._defaults(this);
  }

  UpdateOrderItemQuantityDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _orderItemId = $v.orderItemId;
      _quantity = $v.quantity;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(UpdateOrderItemQuantityDto other) {
    _$v = other as _$UpdateOrderItemQuantityDto;
  }

  @override
  void update(void Function(UpdateOrderItemQuantityDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  UpdateOrderItemQuantityDto build() => _build();

  _$UpdateOrderItemQuantityDto _build() {
    final _$result =
        _$v ??
        _$UpdateOrderItemQuantityDto._(
          orderItemId: BuiltValueNullFieldError.checkNotNull(
            orderItemId,
            r'UpdateOrderItemQuantityDto',
            'orderItemId',
          ),
          quantity: BuiltValueNullFieldError.checkNotNull(
            quantity,
            r'UpdateOrderItemQuantityDto',
            'quantity',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
