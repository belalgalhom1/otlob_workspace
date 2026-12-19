//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'add_vendor_order_item_dto.g.dart';

/// AddVendorOrderItemDto
///
/// Properties:
/// * [productId] - Catalog product ID belonging to this vendor
/// * [variantId] - Variant ID when the catalog product has variants
/// * [optionIds] - Selected option IDs for this catalog product
/// * [quantity] - Quantity of the added/replacement item
/// * [selectedUnit] 
/// * [customName] - Custom item name when adding an unlisted item
/// * [customPrice] - Custom integer unit price in EGP (required for unlisted items; optional override for catalog items)
/// * [specialRequest] 
@BuiltValue()
abstract class AddVendorOrderItemDto implements Built<AddVendorOrderItemDto, AddVendorOrderItemDtoBuilder> {
  /// Catalog product ID belonging to this vendor
  @BuiltValueField(wireName: r'productId')
  String? get productId;

  /// Variant ID when the catalog product has variants
  @BuiltValueField(wireName: r'variantId')
  String? get variantId;

  /// Selected option IDs for this catalog product
  @BuiltValueField(wireName: r'optionIds')
  BuiltList<String>? get optionIds;

  /// Quantity of the added/replacement item
  @BuiltValueField(wireName: r'quantity')
  num get quantity;

  @BuiltValueField(wireName: r'selectedUnit')
  AddVendorOrderItemDtoSelectedUnitEnum? get selectedUnit;
  // enum selectedUnitEnum {  package,  strip,  };

  /// Custom item name when adding an unlisted item
  @BuiltValueField(wireName: r'customName')
  String? get customName;

  /// Custom integer unit price in EGP (required for unlisted items; optional override for catalog items)
  @BuiltValueField(wireName: r'customPrice')
  num? get customPrice;

  @BuiltValueField(wireName: r'specialRequest')
  String? get specialRequest;

  AddVendorOrderItemDto._();

  factory AddVendorOrderItemDto([void updates(AddVendorOrderItemDtoBuilder b)]) = _$AddVendorOrderItemDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AddVendorOrderItemDtoBuilder b) => b
      ..quantity = 1
      ..selectedUnit = AddVendorOrderItemDtoSelectedUnitEnum.valueOf('package');

  @BuiltValueSerializer(custom: true)
  static Serializer<AddVendorOrderItemDto> get serializer => _$AddVendorOrderItemDtoSerializer();
}

class _$AddVendorOrderItemDtoSerializer implements PrimitiveSerializer<AddVendorOrderItemDto> {
  @override
  final Iterable<Type> types = const [AddVendorOrderItemDto, _$AddVendorOrderItemDto];

  @override
  final String wireName = r'AddVendorOrderItemDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AddVendorOrderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.productId != null) {
      yield r'productId';
      yield serializers.serialize(
        object.productId,
        specifiedType: const FullType(String),
      );
    }
    if (object.variantId != null) {
      yield r'variantId';
      yield serializers.serialize(
        object.variantId,
        specifiedType: const FullType(String),
      );
    }
    if (object.optionIds != null) {
      yield r'optionIds';
      yield serializers.serialize(
        object.optionIds,
        specifiedType: const FullType(BuiltList, [FullType(String)]),
      );
    }
    yield r'quantity';
    yield serializers.serialize(
      object.quantity,
      specifiedType: const FullType(num),
    );
    if (object.selectedUnit != null) {
      yield r'selectedUnit';
      yield serializers.serialize(
        object.selectedUnit,
        specifiedType: const FullType(AddVendorOrderItemDtoSelectedUnitEnum),
      );
    }
    if (object.customName != null) {
      yield r'customName';
      yield serializers.serialize(
        object.customName,
        specifiedType: const FullType(String),
      );
    }
    if (object.customPrice != null) {
      yield r'customPrice';
      yield serializers.serialize(
        object.customPrice,
        specifiedType: const FullType(num),
      );
    }
    if (object.specialRequest != null) {
      yield r'specialRequest';
      yield serializers.serialize(
        object.specialRequest,
        specifiedType: const FullType(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    AddVendorOrderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AddVendorOrderItemDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'productId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.productId = valueDes;
          break;
        case r'variantId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.variantId = valueDes;
          break;
        case r'optionIds':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.optionIds.replace(valueDes);
          break;
        case r'quantity':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.quantity = valueDes;
          break;
        case r'selectedUnit':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(AddVendorOrderItemDtoSelectedUnitEnum),
          ) as AddVendorOrderItemDtoSelectedUnitEnum;
          result.selectedUnit = valueDes;
          break;
        case r'customName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.customName = valueDes;
          break;
        case r'customPrice':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.customPrice = valueDes;
          break;
        case r'specialRequest':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.specialRequest = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AddVendorOrderItemDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AddVendorOrderItemDtoBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}

class AddVendorOrderItemDtoSelectedUnitEnum extends EnumClass {

  @BuiltValueEnumConst(wireName: r'package')
  static const AddVendorOrderItemDtoSelectedUnitEnum package = _$addVendorOrderItemDtoSelectedUnitEnum_package;
  @BuiltValueEnumConst(wireName: r'strip')
  static const AddVendorOrderItemDtoSelectedUnitEnum strip = _$addVendorOrderItemDtoSelectedUnitEnum_strip;

  static Serializer<AddVendorOrderItemDtoSelectedUnitEnum> get serializer => _$addVendorOrderItemDtoSelectedUnitEnumSerializer;

  const AddVendorOrderItemDtoSelectedUnitEnum._(String name): super(name);

  static BuiltSet<AddVendorOrderItemDtoSelectedUnitEnum> get values => _$addVendorOrderItemDtoSelectedUnitEnumValues;
  static AddVendorOrderItemDtoSelectedUnitEnum valueOf(String name) => _$addVendorOrderItemDtoSelectedUnitEnumValueOf(name);
}

