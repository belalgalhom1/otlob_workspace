//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'delete_notification_response_dto.g.dart';

/// DeleteNotificationResponseDto
///
/// Properties:
/// * [deleted] 
@BuiltValue()
abstract class DeleteNotificationResponseDto implements Built<DeleteNotificationResponseDto, DeleteNotificationResponseDtoBuilder> {
  @BuiltValueField(wireName: r'deleted')
  bool get deleted;

  DeleteNotificationResponseDto._();

  factory DeleteNotificationResponseDto([void updates(DeleteNotificationResponseDtoBuilder b)]) = _$DeleteNotificationResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(DeleteNotificationResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<DeleteNotificationResponseDto> get serializer => _$DeleteNotificationResponseDtoSerializer();
}

class _$DeleteNotificationResponseDtoSerializer implements PrimitiveSerializer<DeleteNotificationResponseDto> {
  @override
  final Iterable<Type> types = const [DeleteNotificationResponseDto, _$DeleteNotificationResponseDto];

  @override
  final String wireName = r'DeleteNotificationResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    DeleteNotificationResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'deleted';
    yield serializers.serialize(
      object.deleted,
      specifiedType: const FullType(bool),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    DeleteNotificationResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required DeleteNotificationResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'deleted':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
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
  DeleteNotificationResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = DeleteNotificationResponseDtoBuilder();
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

