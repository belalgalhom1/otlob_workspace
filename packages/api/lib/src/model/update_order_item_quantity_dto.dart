//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'update_order_item_quantity_dto.g.dart';

/// UpdateOrderItemQuantityDto
///
/// Properties:
/// * [orderItemId] - Existing OrderItem ID belonging to this vendor fulfillment
/// * [quantity] - Updated quantity for this item
@BuiltValue()
abstract class UpdateOrderItemQuantityDto implements Built<UpdateOrderItemQuantityDto, UpdateOrderItemQuantityDtoBuilder> {
  /// Existing OrderItem ID belonging to this vendor fulfillment
  @BuiltValueField(wireName: r'orderItemId')
  String get orderItemId;

  /// Updated quantity for this item
  @BuiltValueField(wireName: r'quantity')
  num get quantity;

  UpdateOrderItemQuantityDto._();

  factory UpdateOrderItemQuantityDto([void updates(UpdateOrderItemQuantityDtoBuilder b)]) = _$UpdateOrderItemQuantityDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(UpdateOrderItemQuantityDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<UpdateOrderItemQuantityDto> get serializer => _$UpdateOrderItemQuantityDtoSerializer();
}

class _$UpdateOrderItemQuantityDtoSerializer implements PrimitiveSerializer<UpdateOrderItemQuantityDto> {
  @override
  final Iterable<Type> types = const [UpdateOrderItemQuantityDto, _$UpdateOrderItemQuantityDto];

  @override
  final String wireName = r'UpdateOrderItemQuantityDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    UpdateOrderItemQuantityDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'orderItemId';
    yield serializers.serialize(
      object.orderItemId,
      specifiedType: const FullType(String),
    );
    yield r'quantity';
    yield serializers.serialize(
      object.quantity,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    UpdateOrderItemQuantityDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required UpdateOrderItemQuantityDtoBuilder result,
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
        case r'quantity':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.quantity = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  UpdateOrderItemQuantityDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = UpdateOrderItemQuantityDtoBuilder();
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

