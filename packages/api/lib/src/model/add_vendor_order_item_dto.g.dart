// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_vendor_order_item_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const AddVendorOrderItemDtoSelectedUnitEnum
_$addVendorOrderItemDtoSelectedUnitEnum_package =
    const AddVendorOrderItemDtoSelectedUnitEnum._('package');
const AddVendorOrderItemDtoSelectedUnitEnum
_$addVendorOrderItemDtoSelectedUnitEnum_strip =
    const AddVendorOrderItemDtoSelectedUnitEnum._('strip');

AddVendorOrderItemDtoSelectedUnitEnum
_$addVendorOrderItemDtoSelectedUnitEnumValueOf(String name) {
  switch (name) {
    case 'package':
      return _$addVendorOrderItemDtoSelectedUnitEnum_package;
    case 'strip':
      return _$addVendorOrderItemDtoSelectedUnitEnum_strip;
    default:
      throw ArgumentError(name);
  }
}

final BuiltSet<AddVendorOrderItemDtoSelectedUnitEnum>
_$addVendorOrderItemDtoSelectedUnitEnumValues =
    BuiltSet<AddVendorOrderItemDtoSelectedUnitEnum>(
      const <AddVendorOrderItemDtoSelectedUnitEnum>[
        _$addVendorOrderItemDtoSelectedUnitEnum_package,
        _$addVendorOrderItemDtoSelectedUnitEnum_strip,
      ],
    );

Serializer<AddVendorOrderItemDtoSelectedUnitEnum>
_$addVendorOrderItemDtoSelectedUnitEnumSerializer =
    _$AddVendorOrderItemDtoSelectedUnitEnumSerializer();

class _$AddVendorOrderItemDtoSelectedUnitEnumSerializer
    implements PrimitiveSerializer<AddVendorOrderItemDtoSelectedUnitEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'package': 'package',
    'strip': 'strip',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'package': 'package',
    'strip': 'strip',
  };

  @override
  final Iterable<Type> types = const <Type>[
    AddVendorOrderItemDtoSelectedUnitEnum,
  ];
  @override
  final String wireName = 'AddVendorOrderItemDtoSelectedUnitEnum';

  @override
  Object serialize(
    Serializers serializers,
    AddVendorOrderItemDtoSelectedUnitEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  AddVendorOrderItemDtoSelectedUnitEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => AddVendorOrderItemDtoSelectedUnitEnum.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

class _$AddVendorOrderItemDto extends AddVendorOrderItemDto {
  @override
  final String? productId;
  @override
  final String? variantId;
  @override
  final BuiltList<String>? optionIds;
  @override
  final num quantity;
  @override
  final AddVendorOrderItemDtoSelectedUnitEnum? selectedUnit;
  @override
  final String? customName;
  @override
  final num? customPrice;
  @override
  final String? specialRequest;

  factory _$AddVendorOrderItemDto([
    void Function(AddVendorOrderItemDtoBuilder)? updates,
  ]) => (AddVendorOrderItemDtoBuilder()..update(updates))._build();

  _$AddVendorOrderItemDto._({
    this.productId,
    this.variantId,
    this.optionIds,
    required this.quantity,
    this.selectedUnit,
    this.customName,
    this.customPrice,
    this.specialRequest,
  }) : super._();
  @override
  AddVendorOrderItemDto rebuild(
    void Function(AddVendorOrderItemDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  AddVendorOrderItemDtoBuilder toBuilder() =>
      AddVendorOrderItemDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AddVendorOrderItemDto &&
        productId == other.productId &&
        variantId == other.variantId &&
        optionIds == other.optionIds &&
        quantity == other.quantity &&
        selectedUnit == other.selectedUnit &&
        customName == other.customName &&
        customPrice == other.customPrice &&
        specialRequest == other.specialRequest;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, productId.hashCode);
    _$hash = $jc(_$hash, variantId.hashCode);
    _$hash = $jc(_$hash, optionIds.hashCode);
    _$hash = $jc(_$hash, quantity.hashCode);
    _$hash = $jc(_$hash, selectedUnit.hashCode);
    _$hash = $jc(_$hash, customName.hashCode);
    _$hash = $jc(_$hash, customPrice.hashCode);
    _$hash = $jc(_$hash, specialRequest.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AddVendorOrderItemDto')
          ..add('productId', productId)
          ..add('variantId', variantId)
          ..add('optionIds', optionIds)
          ..add('quantity', quantity)
          ..add('selectedUnit', selectedUnit)
          ..add('customName', customName)
          ..add('customPrice', customPrice)
          ..add('specialRequest', specialRequest))
        .toString();
  }
}

class AddVendorOrderItemDtoBuilder
    implements Builder<AddVendorOrderItemDto, AddVendorOrderItemDtoBuilder> {
  _$AddVendorOrderItemDto? _$v;

  String? _productId;
  String? get productId => _$this._productId;
  set productId(String? productId) => _$this._productId = productId;

  String? _variantId;
  String? get variantId => _$this._variantId;
  set variantId(String? variantId) => _$this._variantId = variantId;

  ListBuilder<String>? _optionIds;
  ListBuilder<String> get optionIds =>
      _$this._optionIds ??= ListBuilder<String>();
  set optionIds(ListBuilder<String>? optionIds) =>
      _$this._optionIds = optionIds;

  num? _quantity;
  num? get quantity => _$this._quantity;
  set quantity(num? quantity) => _$this._quantity = quantity;

  AddVendorOrderItemDtoSelectedUnitEnum? _selectedUnit;
  AddVendorOrderItemDtoSelectedUnitEnum? get selectedUnit =>
      _$this._selectedUnit;
  set selectedUnit(AddVendorOrderItemDtoSelectedUnitEnum? selectedUnit) =>
      _$this._selectedUnit = selectedUnit;

  String? _customName;
  String? get customName => _$this._customName;
  set customName(String? customName) => _$this._customName = customName;

  num? _customPrice;
  num? get customPrice => _$this._customPrice;
  set customPrice(num? customPrice) => _$this._customPrice = customPrice;

  String? _specialRequest;
  String? get specialRequest => _$this._specialRequest;
  set specialRequest(String? specialRequest) =>
      _$this._specialRequest = specialRequest;

  AddVendorOrderItemDtoBuilder() {
    AddVendorOrderItemDto._defaults(this);
  }

  AddVendorOrderItemDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _productId = $v.productId;
      _variantId = $v.variantId;
      _optionIds = $v.optionIds?.toBuilder();
      _quantity = $v.quantity;
      _selectedUnit = $v.selectedUnit;
      _customName = $v.customName;
      _customPrice = $v.customPrice;
      _specialRequest = $v.specialRequest;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AddVendorOrderItemDto other) {
    _$v = other as _$AddVendorOrderItemDto;
  }

  @override
  void update(void Function(AddVendorOrderItemDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AddVendorOrderItemDto build() => _build();

  _$AddVendorOrderItemDto _build() {
    _$AddVendorOrderItemDto _$result;
    try {
      _$result =
          _$v ??
          _$AddVendorOrderItemDto._(
            productId: productId,
            variantId: variantId,
            optionIds: _optionIds?.build(),
            quantity: BuiltValueNullFieldError.checkNotNull(
              quantity,
              r'AddVendorOrderItemDto',
              'quantity',
            ),
            selectedUnit: selectedUnit,
            customName: customName,
            customPrice: customPrice,
            specialRequest: specialRequest,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'optionIds';
        _optionIds?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'AddVendorOrderItemDto',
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
