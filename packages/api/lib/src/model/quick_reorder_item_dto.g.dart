// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quick_reorder_item_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const QuickReorderItemDtoSelectedUnitEnum
_$quickReorderItemDtoSelectedUnitEnum_package =
    const QuickReorderItemDtoSelectedUnitEnum._('package');
const QuickReorderItemDtoSelectedUnitEnum
_$quickReorderItemDtoSelectedUnitEnum_strip =
    const QuickReorderItemDtoSelectedUnitEnum._('strip');

QuickReorderItemDtoSelectedUnitEnum
_$quickReorderItemDtoSelectedUnitEnumValueOf(String name) {
  switch (name) {
    case 'package':
      return _$quickReorderItemDtoSelectedUnitEnum_package;
    case 'strip':
      return _$quickReorderItemDtoSelectedUnitEnum_strip;
    default:
      throw ArgumentError(name);
  }
}

final BuiltSet<QuickReorderItemDtoSelectedUnitEnum>
_$quickReorderItemDtoSelectedUnitEnumValues =
    BuiltSet<QuickReorderItemDtoSelectedUnitEnum>(
      const <QuickReorderItemDtoSelectedUnitEnum>[
        _$quickReorderItemDtoSelectedUnitEnum_package,
        _$quickReorderItemDtoSelectedUnitEnum_strip,
      ],
    );

Serializer<QuickReorderItemDtoSelectedUnitEnum>
_$quickReorderItemDtoSelectedUnitEnumSerializer =
    _$QuickReorderItemDtoSelectedUnitEnumSerializer();

class _$QuickReorderItemDtoSelectedUnitEnumSerializer
    implements PrimitiveSerializer<QuickReorderItemDtoSelectedUnitEnum> {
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
    QuickReorderItemDtoSelectedUnitEnum,
  ];
  @override
  final String wireName = 'QuickReorderItemDtoSelectedUnitEnum';

  @override
  Object serialize(
    Serializers serializers,
    QuickReorderItemDtoSelectedUnitEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  QuickReorderItemDtoSelectedUnitEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => QuickReorderItemDtoSelectedUnitEnum.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

class _$QuickReorderItemDto extends QuickReorderItemDto {
  @override
  final String key;
  @override
  final String productId;
  @override
  final String productName;
  @override
  final JsonObject? productNameAr;
  @override
  final JsonObject? variantId;
  @override
  final JsonObject? variantName;
  @override
  final JsonObject? variantNameAr;
  @override
  final QuickReorderItemDtoSelectedUnitEnum selectedUnit;
  @override
  final BuiltList<String> optionIds;
  @override
  final BuiltList<QuickReorderOptionDto> options;
  @override
  final JsonObject? imageUrl;
  @override
  final num unitPrice;
  @override
  final JsonObject? originalPrice;
  @override
  final String vendorId;
  @override
  final String vendorName;
  @override
  final JsonObject? vendorNameAr;
  @override
  final JsonObject? vendorLogo;
  @override
  final String vendorStatus;
  @override
  final bool isVendorOpen;
  @override
  final num orderCount;
  @override
  final String lastOrderedAt;

  factory _$QuickReorderItemDto([
    void Function(QuickReorderItemDtoBuilder)? updates,
  ]) => (QuickReorderItemDtoBuilder()..update(updates))._build();

  _$QuickReorderItemDto._({
    required this.key,
    required this.productId,
    required this.productName,
    this.productNameAr,
    this.variantId,
    this.variantName,
    this.variantNameAr,
    required this.selectedUnit,
    required this.optionIds,
    required this.options,
    this.imageUrl,
    required this.unitPrice,
    this.originalPrice,
    required this.vendorId,
    required this.vendorName,
    this.vendorNameAr,
    this.vendorLogo,
    required this.vendorStatus,
    required this.isVendorOpen,
    required this.orderCount,
    required this.lastOrderedAt,
  }) : super._();
  @override
  QuickReorderItemDto rebuild(
    void Function(QuickReorderItemDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  QuickReorderItemDtoBuilder toBuilder() =>
      QuickReorderItemDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is QuickReorderItemDto &&
        key == other.key &&
        productId == other.productId &&
        productName == other.productName &&
        productNameAr == other.productNameAr &&
        variantId == other.variantId &&
        variantName == other.variantName &&
        variantNameAr == other.variantNameAr &&
        selectedUnit == other.selectedUnit &&
        optionIds == other.optionIds &&
        options == other.options &&
        imageUrl == other.imageUrl &&
        unitPrice == other.unitPrice &&
        originalPrice == other.originalPrice &&
        vendorId == other.vendorId &&
        vendorName == other.vendorName &&
        vendorNameAr == other.vendorNameAr &&
        vendorLogo == other.vendorLogo &&
        vendorStatus == other.vendorStatus &&
        isVendorOpen == other.isVendorOpen &&
        orderCount == other.orderCount &&
        lastOrderedAt == other.lastOrderedAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, key.hashCode);
    _$hash = $jc(_$hash, productId.hashCode);
    _$hash = $jc(_$hash, productName.hashCode);
    _$hash = $jc(_$hash, productNameAr.hashCode);
    _$hash = $jc(_$hash, variantId.hashCode);
    _$hash = $jc(_$hash, variantName.hashCode);
    _$hash = $jc(_$hash, variantNameAr.hashCode);
    _$hash = $jc(_$hash, selectedUnit.hashCode);
    _$hash = $jc(_$hash, optionIds.hashCode);
    _$hash = $jc(_$hash, options.hashCode);
    _$hash = $jc(_$hash, imageUrl.hashCode);
    _$hash = $jc(_$hash, unitPrice.hashCode);
    _$hash = $jc(_$hash, originalPrice.hashCode);
    _$hash = $jc(_$hash, vendorId.hashCode);
    _$hash = $jc(_$hash, vendorName.hashCode);
    _$hash = $jc(_$hash, vendorNameAr.hashCode);
    _$hash = $jc(_$hash, vendorLogo.hashCode);
    _$hash = $jc(_$hash, vendorStatus.hashCode);
    _$hash = $jc(_$hash, isVendorOpen.hashCode);
    _$hash = $jc(_$hash, orderCount.hashCode);
    _$hash = $jc(_$hash, lastOrderedAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'QuickReorderItemDto')
          ..add('key', key)
          ..add('productId', productId)
          ..add('productName', productName)
          ..add('productNameAr', productNameAr)
          ..add('variantId', variantId)
          ..add('variantName', variantName)
          ..add('variantNameAr', variantNameAr)
          ..add('selectedUnit', selectedUnit)
          ..add('optionIds', optionIds)
          ..add('options', options)
          ..add('imageUrl', imageUrl)
          ..add('unitPrice', unitPrice)
          ..add('originalPrice', originalPrice)
          ..add('vendorId', vendorId)
          ..add('vendorName', vendorName)
          ..add('vendorNameAr', vendorNameAr)
          ..add('vendorLogo', vendorLogo)
          ..add('vendorStatus', vendorStatus)
          ..add('isVendorOpen', isVendorOpen)
          ..add('orderCount', orderCount)
          ..add('lastOrderedAt', lastOrderedAt))
        .toString();
  }
}

class QuickReorderItemDtoBuilder
    implements Builder<QuickReorderItemDto, QuickReorderItemDtoBuilder> {
  _$QuickReorderItemDto? _$v;

  String? _key;
  String? get key => _$this._key;
  set key(String? key) => _$this._key = key;

  String? _productId;
  String? get productId => _$this._productId;
  set productId(String? productId) => _$this._productId = productId;

  String? _productName;
  String? get productName => _$this._productName;
  set productName(String? productName) => _$this._productName = productName;

  JsonObject? _productNameAr;
  JsonObject? get productNameAr => _$this._productNameAr;
  set productNameAr(JsonObject? productNameAr) =>
      _$this._productNameAr = productNameAr;

  JsonObject? _variantId;
  JsonObject? get variantId => _$this._variantId;
  set variantId(JsonObject? variantId) => _$this._variantId = variantId;

  JsonObject? _variantName;
  JsonObject? get variantName => _$this._variantName;
  set variantName(JsonObject? variantName) => _$this._variantName = variantName;

  JsonObject? _variantNameAr;
  JsonObject? get variantNameAr => _$this._variantNameAr;
  set variantNameAr(JsonObject? variantNameAr) =>
      _$this._variantNameAr = variantNameAr;

  QuickReorderItemDtoSelectedUnitEnum? _selectedUnit;
  QuickReorderItemDtoSelectedUnitEnum? get selectedUnit => _$this._selectedUnit;
  set selectedUnit(QuickReorderItemDtoSelectedUnitEnum? selectedUnit) =>
      _$this._selectedUnit = selectedUnit;

  ListBuilder<String>? _optionIds;
  ListBuilder<String> get optionIds =>
      _$this._optionIds ??= ListBuilder<String>();
  set optionIds(ListBuilder<String>? optionIds) =>
      _$this._optionIds = optionIds;

  ListBuilder<QuickReorderOptionDto>? _options;
  ListBuilder<QuickReorderOptionDto> get options =>
      _$this._options ??= ListBuilder<QuickReorderOptionDto>();
  set options(ListBuilder<QuickReorderOptionDto>? options) =>
      _$this._options = options;

  JsonObject? _imageUrl;
  JsonObject? get imageUrl => _$this._imageUrl;
  set imageUrl(JsonObject? imageUrl) => _$this._imageUrl = imageUrl;

  num? _unitPrice;
  num? get unitPrice => _$this._unitPrice;
  set unitPrice(num? unitPrice) => _$this._unitPrice = unitPrice;

  JsonObject? _originalPrice;
  JsonObject? get originalPrice => _$this._originalPrice;
  set originalPrice(JsonObject? originalPrice) =>
      _$this._originalPrice = originalPrice;

  String? _vendorId;
  String? get vendorId => _$this._vendorId;
  set vendorId(String? vendorId) => _$this._vendorId = vendorId;

  String? _vendorName;
  String? get vendorName => _$this._vendorName;
  set vendorName(String? vendorName) => _$this._vendorName = vendorName;

  JsonObject? _vendorNameAr;
  JsonObject? get vendorNameAr => _$this._vendorNameAr;
  set vendorNameAr(JsonObject? vendorNameAr) =>
      _$this._vendorNameAr = vendorNameAr;

  JsonObject? _vendorLogo;
  JsonObject? get vendorLogo => _$this._vendorLogo;
  set vendorLogo(JsonObject? vendorLogo) => _$this._vendorLogo = vendorLogo;

  String? _vendorStatus;
  String? get vendorStatus => _$this._vendorStatus;
  set vendorStatus(String? vendorStatus) => _$this._vendorStatus = vendorStatus;

  bool? _isVendorOpen;
  bool? get isVendorOpen => _$this._isVendorOpen;
  set isVendorOpen(bool? isVendorOpen) => _$this._isVendorOpen = isVendorOpen;

  num? _orderCount;
  num? get orderCount => _$this._orderCount;
  set orderCount(num? orderCount) => _$this._orderCount = orderCount;

  String? _lastOrderedAt;
  String? get lastOrderedAt => _$this._lastOrderedAt;
  set lastOrderedAt(String? lastOrderedAt) =>
      _$this._lastOrderedAt = lastOrderedAt;

  QuickReorderItemDtoBuilder() {
    QuickReorderItemDto._defaults(this);
  }

  QuickReorderItemDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _key = $v.key;
      _productId = $v.productId;
      _productName = $v.productName;
      _productNameAr = $v.productNameAr;
      _variantId = $v.variantId;
      _variantName = $v.variantName;
      _variantNameAr = $v.variantNameAr;
      _selectedUnit = $v.selectedUnit;
      _optionIds = $v.optionIds.toBuilder();
      _options = $v.options.toBuilder();
      _imageUrl = $v.imageUrl;
      _unitPrice = $v.unitPrice;
      _originalPrice = $v.originalPrice;
      _vendorId = $v.vendorId;
      _vendorName = $v.vendorName;
      _vendorNameAr = $v.vendorNameAr;
      _vendorLogo = $v.vendorLogo;
      _vendorStatus = $v.vendorStatus;
      _isVendorOpen = $v.isVendorOpen;
      _orderCount = $v.orderCount;
      _lastOrderedAt = $v.lastOrderedAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(QuickReorderItemDto other) {
    _$v = other as _$QuickReorderItemDto;
  }

  @override
  void update(void Function(QuickReorderItemDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  QuickReorderItemDto build() => _build();

  _$QuickReorderItemDto _build() {
    _$QuickReorderItemDto _$result;
    try {
      _$result =
          _$v ??
          _$QuickReorderItemDto._(
            key: BuiltValueNullFieldError.checkNotNull(
              key,
              r'QuickReorderItemDto',
              'key',
            ),
            productId: BuiltValueNullFieldError.checkNotNull(
              productId,
              r'QuickReorderItemDto',
              'productId',
            ),
            productName: BuiltValueNullFieldError.checkNotNull(
              productName,
              r'QuickReorderItemDto',
              'productName',
            ),
            productNameAr: productNameAr,
            variantId: variantId,
            variantName: variantName,
            variantNameAr: variantNameAr,
            selectedUnit: BuiltValueNullFieldError.checkNotNull(
              selectedUnit,
              r'QuickReorderItemDto',
              'selectedUnit',
            ),
            optionIds: optionIds.build(),
            options: options.build(),
            imageUrl: imageUrl,
            unitPrice: BuiltValueNullFieldError.checkNotNull(
              unitPrice,
              r'QuickReorderItemDto',
              'unitPrice',
            ),
            originalPrice: originalPrice,
            vendorId: BuiltValueNullFieldError.checkNotNull(
              vendorId,
              r'QuickReorderItemDto',
              'vendorId',
            ),
            vendorName: BuiltValueNullFieldError.checkNotNull(
              vendorName,
              r'QuickReorderItemDto',
              'vendorName',
            ),
            vendorNameAr: vendorNameAr,
            vendorLogo: vendorLogo,
            vendorStatus: BuiltValueNullFieldError.checkNotNull(
              vendorStatus,
              r'QuickReorderItemDto',
              'vendorStatus',
            ),
            isVendorOpen: BuiltValueNullFieldError.checkNotNull(
              isVendorOpen,
              r'QuickReorderItemDto',
              'isVendorOpen',
            ),
            orderCount: BuiltValueNullFieldError.checkNotNull(
              orderCount,
              r'QuickReorderItemDto',
              'orderCount',
            ),
            lastOrderedAt: BuiltValueNullFieldError.checkNotNull(
              lastOrderedAt,
              r'QuickReorderItemDto',
              'lastOrderedAt',
            ),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'optionIds';
        optionIds.build();
        _$failedField = 'options';
        options.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'QuickReorderItemDto',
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
