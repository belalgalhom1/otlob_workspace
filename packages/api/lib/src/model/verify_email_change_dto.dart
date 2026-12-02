//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'verify_email_change_dto.g.dart';

/// VerifyEmailChangeDto
///
/// Properties:
/// * [newEmail] 
/// * [code] 
@BuiltValue()
abstract class VerifyEmailChangeDto implements Built<VerifyEmailChangeDto, VerifyEmailChangeDtoBuilder> {
  @BuiltValueField(wireName: r'newEmail')
  String get newEmail;

  @BuiltValueField(wireName: r'code')
  String get code;

  VerifyEmailChangeDto._();

  factory VerifyEmailChangeDto([void updates(VerifyEmailChangeDtoBuilder b)]) = _$VerifyEmailChangeDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(VerifyEmailChangeDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<VerifyEmailChangeDto> get serializer => _$VerifyEmailChangeDtoSerializer();
}

class _$VerifyEmailChangeDtoSerializer implements PrimitiveSerializer<VerifyEmailChangeDto> {
  @override
  final Iterable<Type> types = const [VerifyEmailChangeDto, _$VerifyEmailChangeDto];

  @override
  final String wireName = r'VerifyEmailChangeDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    VerifyEmailChangeDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'newEmail';
    yield serializers.serialize(
      object.newEmail,
      specifiedType: const FullType(String),
    );
    yield r'code';
    yield serializers.serialize(
      object.code,
      specifiedType: const FullType(String),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    VerifyEmailChangeDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required VerifyEmailChangeDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'newEmail':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.newEmail = valueDes;
          break;
        case r'code':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.code = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  VerifyEmailChangeDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = VerifyEmailChangeDtoBuilder();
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

