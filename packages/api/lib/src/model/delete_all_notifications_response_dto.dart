//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'delete_all_notifications_response_dto.g.dart';

/// DeleteAllNotificationsResponseDto
///
/// Properties:
/// * [deleted] 
@BuiltValue()
abstract class DeleteAllNotificationsResponseDto implements Built<DeleteAllNotificationsResponseDto, DeleteAllNotificationsResponseDtoBuilder> {
  @BuiltValueField(wireName: r'deleted')
  num get deleted;

  DeleteAllNotificationsResponseDto._();

  factory DeleteAllNotificationsResponseDto([void updates(DeleteAllNotificationsResponseDtoBuilder b)]) = _$DeleteAllNotificationsResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(DeleteAllNotificationsResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<DeleteAllNotificationsResponseDto> get serializer => _$DeleteAllNotificationsResponseDtoSerializer();
}

class _$DeleteAllNotificationsResponseDtoSerializer implements PrimitiveSerializer<DeleteAllNotificationsResponseDto> {
  @override
  final Iterable<Type> types = const [DeleteAllNotificationsResponseDto, _$DeleteAllNotificationsResponseDto];

  @override
  final String wireName = r'DeleteAllNotificationsResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    DeleteAllNotificationsResponseDto object, {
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
    DeleteAllNotificationsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required DeleteAllNotificationsResponseDtoBuilder result,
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
  DeleteAllNotificationsResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = DeleteAllNotificationsResponseDtoBuilder();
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

