//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/add_vendor_order_item_dto.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'replace_vendor_order_item_dto.g.dart';

/// ReplaceVendorOrderItemDto
///
/// Properties:
/// * [orderItemId] - Existing OrderItem ID to mark unavailable and replace
/// * [replacement] - Replacement item details
@BuiltValue()
abstract class ReplaceVendorOrderItemDto implements Built<ReplaceVendorOrderItemDto, ReplaceVendorOrderItemDtoBuilder> {
  /// Existing OrderItem ID to mark unavailable and replace
  @BuiltValueField(wireName: r'orderItemId')
  String get orderItemId;

  /// Replacement item details
  @BuiltValueField(wireName: r'replacement')
  AddVendorOrderItemDto get replacement;

  ReplaceVendorOrderItemDto._();

  factory ReplaceVendorOrderItemDto([void updates(ReplaceVendorOrderItemDtoBuilder b)]) = _$ReplaceVendorOrderItemDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ReplaceVendorOrderItemDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ReplaceVendorOrderItemDto> get serializer => _$ReplaceVendorOrderItemDtoSerializer();
}

class _$ReplaceVendorOrderItemDtoSerializer implements PrimitiveSerializer<ReplaceVendorOrderItemDto> {
  @override
  final Iterable<Type> types = const [ReplaceVendorOrderItemDto, _$ReplaceVendorOrderItemDto];

  @override
  final String wireName = r'ReplaceVendorOrderItemDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ReplaceVendorOrderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'orderItemId';
    yield serializers.serialize(
      object.orderItemId,
      specifiedType: const FullType(String),
    );
    yield r'replacement';
    yield serializers.serialize(
      object.replacement,
      specifiedType: const FullType(AddVendorOrderItemDto),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    ReplaceVendorOrderItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ReplaceVendorOrderItemDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'orderItemId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.orderItemId = valueDes;
          break;
        case r'replacement':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(AddVendorOrderItemDto),
          ) as AddVendorOrderItemDto;
          result.replacement.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ReplaceVendorOrderItemDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ReplaceVendorOrderItemDtoBuilder();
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

