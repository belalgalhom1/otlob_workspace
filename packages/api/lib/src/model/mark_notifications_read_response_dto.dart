//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'mark_notifications_read_response_dto.g.dart';

/// MarkNotificationsReadResponseDto
///
/// Properties:
/// * [marked] 
@BuiltValue()
abstract class MarkNotificationsReadResponseDto implements Built<MarkNotificationsReadResponseDto, MarkNotificationsReadResponseDtoBuilder> {
  @BuiltValueField(wireName: r'marked')
  num get marked;

  MarkNotificationsReadResponseDto._();

  factory MarkNotificationsReadResponseDto([void updates(MarkNotificationsReadResponseDtoBuilder b)]) = _$MarkNotificationsReadResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MarkNotificationsReadResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MarkNotificationsReadResponseDto> get serializer => _$MarkNotificationsReadResponseDtoSerializer();
}

class _$MarkNotificationsReadResponseDtoSerializer implements PrimitiveSerializer<MarkNotificationsReadResponseDto> {
  @override
  final Iterable<Type> types = const [MarkNotificationsReadResponseDto, _$MarkNotificationsReadResponseDto];

  @override
  final String wireName = r'MarkNotificationsReadResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MarkNotificationsReadResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'marked';
    yield serializers.serialize(
      object.marked,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    MarkNotificationsReadResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MarkNotificationsReadResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'marked':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.marked = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MarkNotificationsReadResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = MarkNotificationsReadResponseDtoBuilder();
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

