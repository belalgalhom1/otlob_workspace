//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/quick_reorder_option_dto.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'quick_reorder_item_dto.g.dart';

/// QuickReorderItemDto
///
/// Properties:
/// * [key] - Stable deduplication key for (vendorId, productId, variantId, selectedUnit, optionIds)
/// * [productId] 
/// * [productName] 
/// * [productNameAr] 
/// * [variantId] 
/// * [variantName] 
/// * [variantNameAr] 
/// * [selectedUnit] 
/// * [optionIds] 
/// * [options] 
/// * [imageUrl] 
/// * [unitPrice] - Current live unit price (EGP), including active offers, strip pricing, and selected option add-ons
/// * [originalPrice] - Original unit price before active offer / comparePrice discount, if discounted
/// * [vendorId] 
/// * [vendorName] 
/// * [vendorNameAr] 
/// * [vendorLogo] 
/// * [vendorStatus] 
/// * [isVendorOpen] 
/// * [orderCount] - Number of past delivered orders containing this exact item
/// * [lastOrderedAt] - ISO timestamp of the most recent delivered order for this item
@BuiltValue()
abstract class QuickReorderItemDto implements Built<QuickReorderItemDto, QuickReorderItemDtoBuilder> {
  /// Stable deduplication key for (vendorId, productId, variantId, selectedUnit, optionIds)
  @BuiltValueField(wireName: r'key')
  String get key;

  @BuiltValueField(wireName: r'productId')
  String get productId;

  @BuiltValueField(wireName: r'productName')
  String get productName;

  @BuiltValueField(wireName: r'productNameAr')
  JsonObject? get productNameAr;

  @BuiltValueField(wireName: r'variantId')
  JsonObject? get variantId;

  @BuiltValueField(wireName: r'variantName')
  JsonObject? get variantName;

  @BuiltValueField(wireName: r'variantNameAr')
  JsonObject? get variantNameAr;

  @BuiltValueField(wireName: r'selectedUnit')
  QuickReorderItemDtoSelectedUnitEnum get selectedUnit;
  // enum selectedUnitEnum {  package,  strip,  };

  @BuiltValueField(wireName: r'optionIds')
  BuiltList<String> get optionIds;

  @BuiltValueField(wireName: r'options')
  BuiltList<QuickReorderOptionDto> get options;

  @BuiltValueField(wireName: r'imageUrl')
  JsonObject? get imageUrl;

  /// Current live unit price (EGP), including active offers, strip pricing, and selected option add-ons
  @BuiltValueField(wireName: r'unitPrice')
  num get unitPrice;

  /// Original unit price before active offer / comparePrice discount, if discounted
  @BuiltValueField(wireName: r'originalPrice')
  JsonObject? get originalPrice;

  @BuiltValueField(wireName: r'vendorId')
  String get vendorId;

  @BuiltValueField(wireName: r'vendorName')
  String get vendorName;

  @BuiltValueField(wireName: r'vendorNameAr')
  JsonObject? get vendorNameAr;

  @BuiltValueField(wireName: r'vendorLogo')
  JsonObject? get vendorLogo;

  @BuiltValueField(wireName: r'vendorStatus')
  String get vendorStatus;

  @BuiltValueField(wireName: r'isVendorOpen')
  bool get isVendorOpen;

  /// Number of past delivered orders containing this exact item
  @BuiltValueField(wireName: r'orderCount')
  num get orderCount;

  /// ISO timestamp of the most recent delivered order for this item
  @BuiltValueField(wireName: r'lastOrderedAt')
  String get lastOrderedAt;

  QuickReorderItemDto._();

  factory QuickReorderItemDto([void updates(QuickReorderItemDtoBuilder b)]) = _$QuickReorderItemDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(QuickReorderItemDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<QuickReorderItemDto> get serializer => _$QuickReorderItemDtoSerializer();
}

class _$QuickReorderItemDtoSerializer implements PrimitiveSerializer<QuickReorderItemDto> {
  @override
  final Iterable<Type> types = const [QuickReorderItemDto, _$QuickReorderItemDto];

  @override
  final String wireName = r'QuickReorderItemDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    QuickReorderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'key';
    yield serializers.serialize(
      object.key,
      specifiedType: const FullType(String),
    );
    yield r'productId';
    yield serializers.serialize(
      object.productId,
      specifiedType: const FullType(String),
    );
    yield r'productName';
    yield serializers.serialize(
      object.productName,
      specifiedType: const FullType(String),
    );
    if (object.productNameAr != null) {
      yield r'productNameAr';
      yield serializers.serialize(
        object.productNameAr,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    if (object.variantId != null) {
      yield r'variantId';
      yield serializers.serialize(
        object.variantId,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    if (object.variantName != null) {
      yield r'variantName';
      yield serializers.serialize(
        object.variantName,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    if (object.variantNameAr != null) {
      yield r'variantNameAr';
      yield serializers.serialize(
        object.variantNameAr,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    yield r'selectedUnit';
    yield serializers.serialize(
      object.selectedUnit,
      specifiedType: const FullType(QuickReorderItemDtoSelectedUnitEnum),
    );
    yield r'optionIds';
    yield serializers.serialize(
      object.optionIds,
      specifiedType: const FullType(BuiltList, [FullType(String)]),
    );
    yield r'options';
    yield serializers.serialize(
      object.options,
      specifiedType: const FullType(BuiltList, [FullType(QuickReorderOptionDto)]),
    );
    if (object.imageUrl != null) {
      yield r'imageUrl';
      yield serializers.serialize(
        object.imageUrl,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    yield r'unitPrice';
    yield serializers.serialize(
      object.unitPrice,
      specifiedType: const FullType(num),
    );
    if (object.originalPrice != null) {
      yield r'originalPrice';
      yield serializers.serialize(
        object.originalPrice,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    yield r'vendorId';
    yield serializers.serialize(
      object.vendorId,
      specifiedType: const FullType(String),
    );
    yield r'vendorName';
    yield serializers.serialize(
      object.vendorName,
      specifiedType: const FullType(String),
    );
    if (object.vendorNameAr != null) {
      yield r'vendorNameAr';
      yield serializers.serialize(
        object.vendorNameAr,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    if (object.vendorLogo != null) {
      yield r'vendorLogo';
      yield serializers.serialize(
        object.vendorLogo,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    yield r'vendorStatus';
    yield serializers.serialize(
      object.vendorStatus,
      specifiedType: const FullType(String),
    );
    yield r'isVendorOpen';
    yield serializers.serialize(
      object.isVendorOpen,
      specifiedType: const FullType(bool),
    );
    yield r'orderCount';
    yield serializers.serialize(
      object.orderCount,
      specifiedType: const FullType(num),
    );
    yield r'lastOrderedAt';
    yield serializers.serialize(
      object.lastOrderedAt,
      specifiedType: const FullType(String),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    QuickReorderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required QuickReorderItemDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'key':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.key = valueDes;
          break;
        case r'productId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.productId = valueDes;
          break;
        case r'productName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.productName = valueDes;
          break;
        case r'productNameAr':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.productNameAr = valueDes;
          break;
        case r'variantId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.variantId = valueDes;
          break;
        case r'variantName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.variantName = valueDes;
          break;
        case r'variantNameAr':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.variantNameAr = valueDes;
          break;
        case r'selectedUnit':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(QuickReorderItemDtoSelectedUnitEnum),
          ) as QuickReorderItemDtoSelectedUnitEnum;
          result.selectedUnit = valueDes;
          break;
        case r'optionIds':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.optionIds.replace(valueDes);
          break;
        case r'options':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(QuickReorderOptionDto)]),
          ) as BuiltList<QuickReorderOptionDto>;
          result.options.replace(valueDes);
          break;
        case r'imageUrl':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.imageUrl = valueDes;
          break;
        case r'unitPrice':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.unitPrice = valueDes;
          break;
        case r'originalPrice':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.originalPrice = valueDes;
          break;
        case r'vendorId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.vendorId = valueDes;
          break;
        case r'vendorName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.vendorName = valueDes;
          break;
        case r'vendorNameAr':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.vendorNameAr = valueDes;
          break;
        case r'vendorLogo':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.vendorLogo = valueDes;
          break;
        case r'vendorStatus':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.vendorStatus = valueDes;
          break;
        case r'isVendorOpen':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.isVendorOpen = valueDes;
          break;
        case r'orderCount':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.orderCount = valueDes;
          break;
        case r'lastOrderedAt':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.lastOrderedAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  QuickReorderItemDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = QuickReorderItemDtoBuilder();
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

class QuickReorderItemDtoSelectedUnitEnum extends EnumClass {

  @BuiltValueEnumConst(wireName: r'package')
  static const QuickReorderItemDtoSelectedUnitEnum package = _$quickReorderItemDtoSelectedUnitEnum_package;
  @BuiltValueEnumConst(wireName: r'strip')
  static const QuickReorderItemDtoSelectedUnitEnum strip = _$quickReorderItemDtoSelectedUnitEnum_strip;

  static Serializer<QuickReorderItemDtoSelectedUnitEnum> get serializer => _$quickReorderItemDtoSelectedUnitEnumSerializer;

  const QuickReorderItemDtoSelectedUnitEnum._(String name): super(name);

  static BuiltSet<QuickReorderItemDtoSelectedUnitEnum> get values => _$quickReorderItemDtoSelectedUnitEnumValues;
  static QuickReorderItemDtoSelectedUnitEnum valueOf(String name) => _$quickReorderItemDtoSelectedUnitEnumValueOf(name);
}

