//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'delete_read_notifications_response_dto.g.dart';

/// DeleteReadNotificationsResponseDto
///
/// Properties:
/// * [deleted] 
@BuiltValue()
abstract class DeleteReadNotificationsResponseDto implements Built<DeleteReadNotificationsResponseDto, DeleteReadNotificationsResponseDtoBuilder> {
  @BuiltValueField(wireName: r'deleted')
  num get deleted;

  DeleteReadNotificationsResponseDto._();

  factory DeleteReadNotificationsResponseDto([void updates(DeleteReadNotificationsResponseDtoBuilder b)]) = _$DeleteReadNotificationsResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(DeleteReadNotificationsResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<DeleteReadNotificationsResponseDto> get serializer => _$DeleteReadNotificationsResponseDtoSerializer();
}

class _$DeleteReadNotificationsResponseDtoSerializer implements PrimitiveSerializer<DeleteReadNotificationsResponseDto> {
  @override
  final Iterable<Type> types = const [DeleteReadNotificationsResponseDto, _$DeleteReadNotificationsResponseDto];

  @override
  final String wireName = r'DeleteReadNotificationsResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    DeleteReadNotificationsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'deleted';
    yield serializers.serialize(
      object.deleted,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    DeleteReadNotificationsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required DeleteReadNotificationsResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'deleted':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.deleted = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  DeleteReadNotificationsResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = DeleteReadNotificationsResponseDtoBuilder();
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

