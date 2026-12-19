//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'partner_request_reviewer_dto.g.dart';

/// PartnerRequestReviewerDto
///
/// Properties:
/// * [id] 
/// * [name] 
@BuiltValue()
abstract class PartnerRequestReviewerDto implements Built<PartnerRequestReviewerDto, PartnerRequestReviewerDtoBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'name')
  String? get name;

  PartnerRequestReviewerDto._();

  factory PartnerRequestReviewerDto([void updates(PartnerRequestReviewerDtoBuilder b)]) = _$PartnerRequestReviewerDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PartnerRequestReviewerDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PartnerRequestReviewerDto> get serializer => _$PartnerRequestReviewerDtoSerializer();
}

class _$PartnerRequestReviewerDtoSerializer implements PrimitiveSerializer<PartnerRequestReviewerDto> {
  @override
  final Iterable<Type> types = const [PartnerRequestReviewerDto, _$PartnerRequestReviewerDto];

  @override
  final String wireName = r'PartnerRequestReviewerDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PartnerRequestReviewerDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(
      object.id,
      specifiedType: const FullType(String),
    );
    if (object.name != null) {
      yield r'name';
      yield serializers.serialize(
        object.name,
        specifiedType: const FullType.nullable(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PartnerRequestReviewerDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PartnerRequestReviewerDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.id = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.name = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PartnerRequestReviewerDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PartnerRequestReviewerDtoBuilder();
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

