//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:api/src/model/quick_reorder_item_dto.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'quick_reorder_response_dto.g.dart';

/// QuickReorderResponseDto
///
/// Properties:
/// * [items] 
@BuiltValue()
abstract class QuickReorderResponseDto implements Built<QuickReorderResponseDto, QuickReorderResponseDtoBuilder> {
  @BuiltValueField(wireName: r'items')
  BuiltList<QuickReorderItemDto> get items;

  QuickReorderResponseDto._();

  factory QuickReorderResponseDto([void updates(QuickReorderResponseDtoBuilder b)]) = _$QuickReorderResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(QuickReorderResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<QuickReorderResponseDto> get serializer => _$QuickReorderResponseDtoSerializer();
}

class _$QuickReorderResponseDtoSerializer implements PrimitiveSerializer<QuickReorderResponseDto> {
  @override
  final Iterable<Type> types = const [QuickReorderResponseDto, _$QuickReorderResponseDto];

  @override
  final String wireName = r'QuickReorderResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    QuickReorderResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'items';
    yield serializers.serialize(
      object.items,
      specifiedType: const FullType(BuiltList, [FullType(QuickReorderItemDto)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    QuickReorderResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required QuickReorderResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'items':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(QuickReorderItemDto)]),
          ) as BuiltList<QuickReorderItemDto>;
          result.items.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  QuickReorderResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = QuickReorderResponseDtoBuilder();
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

