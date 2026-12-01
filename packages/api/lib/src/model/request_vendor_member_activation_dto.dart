//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'request_vendor_member_activation_dto.g.dart';

/// RequestVendorMemberActivationDto
///
/// Properties:
/// * [email] 
@BuiltValue()
abstract class RequestVendorMemberActivationDto implements Built<RequestVendorMemberActivationDto, RequestVendorMemberActivationDtoBuilder> {
  @BuiltValueField(wireName: r'email')
  String get email;

  RequestVendorMemberActivationDto._();

  factory RequestVendorMemberActivationDto([void updates(RequestVendorMemberActivationDtoBuilder b)]) = _$RequestVendorMemberActivationDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RequestVendorMemberActivationDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RequestVendorMemberActivationDto> get serializer => _$RequestVendorMemberActivationDtoSerializer();
}

class _$RequestVendorMemberActivationDtoSerializer implements PrimitiveSerializer<RequestVendorMemberActivationDto> {
  @override
  final Iterable<Type> types = const [RequestVendorMemberActivationDto, _$RequestVendorMemberActivationDto];

  @override
  final String wireName = r'RequestVendorMemberActivationDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RequestVendorMemberActivationDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'email';
    yield serializers.serialize(
      object.email,
      specifiedType: const FullType(String),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    RequestVendorMemberActivationDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RequestVendorMemberActivationDtoBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RequestVendorMemberActivationDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RequestVendorMemberActivationDtoBuilder();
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

