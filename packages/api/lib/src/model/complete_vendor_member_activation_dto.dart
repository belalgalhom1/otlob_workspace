//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'complete_vendor_member_activation_dto.g.dart';

/// CompleteVendorMemberActivationDto
///
/// Properties:
/// * [email] 
/// * [code] 
/// * [name] 
/// * [password] 
@BuiltValue()
abstract class CompleteVendorMemberActivationDto implements Built<CompleteVendorMemberActivationDto, CompleteVendorMemberActivationDtoBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  @BuiltValueField(wireName: r'code')
  String get code;

  @BuiltValueField(wireName: r'name')
  String get name;

  @BuiltValueField(wireName: r'password')
  String get password;

  CompleteVendorMemberActivationDto._();

  factory CompleteVendorMemberActivationDto([void updates(CompleteVendorMemberActivationDtoBuilder b)]) = _$CompleteVendorMemberActivationDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CompleteVendorMemberActivationDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CompleteVendorMemberActivationDto> get serializer => _$CompleteVendorMemberActivationDtoSerializer();
}

class _$CompleteVendorMemberActivationDtoSerializer implements PrimitiveSerializer<CompleteVendorMemberActivationDto> {
  @override
  final Iterable<Type> types = const [CompleteVendorMemberActivationDto, _$CompleteVendorMemberActivationDto];

  @override
  final String wireName = r'CompleteVendorMemberActivationDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CompleteVendorMemberActivationDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(
      object.email,
      specifiedType: const FullType(String),
    );
    yield r'code';
    yield serializers.serialize(
      object.code,
      specifiedType: const FullType(String),
    );
    yield r'name';
    yield serializers.serialize(
      object.name,
      specifiedType: const FullType(String),
    );
    yield r'password';
    yield serializers.serialize(
      object.password,
      specifiedType: const FullType(String),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    CompleteVendorMemberActivationDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CompleteVendorMemberActivationDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'email':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.email = valueDes;
          break;
        case r'code':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.code = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.name = valueDes;
          break;
        case r'password':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.password = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CompleteVendorMemberActivationDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CompleteVendorMemberActivationDtoBuilder();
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

