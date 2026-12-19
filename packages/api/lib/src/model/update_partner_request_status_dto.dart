//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/partner_request_status.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'update_partner_request_status_dto.g.dart';

/// UpdatePartnerRequestStatusDto
///
/// Properties:
/// * [status] 
/// * [adminNotes] 
@BuiltValue()
abstract class UpdatePartnerRequestStatusDto implements Built<UpdatePartnerRequestStatusDto, UpdatePartnerRequestStatusDtoBuilder> {
  @BuiltValueField(wireName: r'status')
  PartnerRequestStatus get status;
  // enum statusEnum {  PENDING,  CONTACTED,  APPROVED,  REJECTED,  };

  @BuiltValueField(wireName: r'adminNotes')
  String? get adminNotes;

  UpdatePartnerRequestStatusDto._();

  factory UpdatePartnerRequestStatusDto([void updates(UpdatePartnerRequestStatusDtoBuilder b)]) = _$UpdatePartnerRequestStatusDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(UpdatePartnerRequestStatusDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<UpdatePartnerRequestStatusDto> get serializer => _$UpdatePartnerRequestStatusDtoSerializer();
}

class _$UpdatePartnerRequestStatusDtoSerializer implements PrimitiveSerializer<UpdatePartnerRequestStatusDto> {
  @override
  final Iterable<Type> types = const [UpdatePartnerRequestStatusDto, _$UpdatePartnerRequestStatusDto];

  @override
  final String wireName = r'UpdatePartnerRequestStatusDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    UpdatePartnerRequestStatusDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'status';
    yield serializers.serialize(
      object.status,
      specifiedType: const FullType(PartnerRequestStatus),
    );
    if (object.adminNotes != null) {
      yield r'adminNotes';
      yield serializers.serialize(
        object.adminNotes,
        specifiedType: const FullType(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    UpdatePartnerRequestStatusDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required UpdatePartnerRequestStatusDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'status':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PartnerRequestStatus),
          ) as PartnerRequestStatus;
          result.status = valueDes;
          break;
        case r'adminNotes':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.adminNotes = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  UpdatePartnerRequestStatusDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = UpdatePartnerRequestStatusDtoBuilder();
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

