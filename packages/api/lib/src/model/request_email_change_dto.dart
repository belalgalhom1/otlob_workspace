//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'request_email_change_dto.g.dart';

/// RequestEmailChangeDto
///
/// Properties:
/// * [newEmail] 
/// * [currentPassword] - Required when the account has a password set (except when resending OTP to the same already-authorized pending email)
@BuiltValue()
abstract class RequestEmailChangeDto implements Built<RequestEmailChangeDto, RequestEmailChangeDtoBuilder> {
  @BuiltValueField(wireName: r'newEmail')
  String get newEmail;

  /// Required when the account has a password set (except when resending OTP to the same already-authorized pending email)
  @BuiltValueField(wireName: r'currentPassword')
  String? get currentPassword;

  RequestEmailChangeDto._();

  factory RequestEmailChangeDto([void updates(RequestEmailChangeDtoBuilder b)]) = _$RequestEmailChangeDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RequestEmailChangeDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RequestEmailChangeDto> get serializer => _$RequestEmailChangeDtoSerializer();
}

class _$RequestEmailChangeDtoSerializer implements PrimitiveSerializer<RequestEmailChangeDto> {
  @override
  final Iterable<Type> types = const [RequestEmailChangeDto, _$RequestEmailChangeDto];

  @override
  final String wireName = r'RequestEmailChangeDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RequestEmailChangeDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'newEmail';
    yield serializers.serialize(
      object.newEmail,
      specifiedType: const FullType(String),
    );
    if (object.currentPassword != null) {
      yield r'currentPassword';
      yield serializers.serialize(
        object.currentPassword,
        specifiedType: const FullType(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    RequestEmailChangeDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RequestEmailChangeDtoBuilder result,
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
        case r'currentPassword':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.currentPassword = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RequestEmailChangeDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RequestEmailChangeDtoBuilder();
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

