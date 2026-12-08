//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'dispatch_announcement_response_dto.g.dart';

/// DispatchAnnouncementResponseDto
///
/// Properties:
/// * [success] 
/// * [queued] 
/// * [audience] 
@BuiltValue()
abstract class DispatchAnnouncementResponseDto implements Built<DispatchAnnouncementResponseDto, DispatchAnnouncementResponseDtoBuilder> {
  @BuiltValueField(wireName: r'success')
  bool get success;

  @BuiltValueField(wireName: r'queued')
  bool get queued;

  @BuiltValueField(wireName: r'audience')
  DispatchAnnouncementResponseDtoAudienceEnum get audience;
  // enum audienceEnum {  CUSTOMERS,  DRIVERS,  VENDORS,  ADMINS,  ALL,  };

  DispatchAnnouncementResponseDto._();

  factory DispatchAnnouncementResponseDto([void updates(DispatchAnnouncementResponseDtoBuilder b)]) = _$DispatchAnnouncementResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(DispatchAnnouncementResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<DispatchAnnouncementResponseDto> get serializer => _$DispatchAnnouncementResponseDtoSerializer();
}

class _$DispatchAnnouncementResponseDtoSerializer implements PrimitiveSerializer<DispatchAnnouncementResponseDto> {
  @override
  final Iterable<Type> types = const [DispatchAnnouncementResponseDto, _$DispatchAnnouncementResponseDto];

  @override
  final String wireName = r'DispatchAnnouncementResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    DispatchAnnouncementResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'success';
    yield serializers.serialize(
      object.success,
      specifiedType: const FullType(bool),
    );
    yield r'queued';
    yield serializers.serialize(
      object.queued,
      specifiedType: const FullType(bool),
    );
    yield r'audience';
    yield serializers.serialize(
      object.audience,
      specifiedType: const FullType(DispatchAnnouncementResponseDtoAudienceEnum),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    DispatchAnnouncementResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required DispatchAnnouncementResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'success':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.success = valueDes;
          break;
        case r'queued':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.queued = valueDes;
          break;
        case r'audience':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(DispatchAnnouncementResponseDtoAudienceEnum),
          ) as DispatchAnnouncementResponseDtoAudienceEnum;
          result.audience = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  DispatchAnnouncementResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = DispatchAnnouncementResponseDtoBuilder();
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

class DispatchAnnouncementResponseDtoAudienceEnum extends EnumClass {

  @BuiltValueEnumConst(wireName: r'CUSTOMERS')
  static const DispatchAnnouncementResponseDtoAudienceEnum CUSTOMERS = _$dispatchAnnouncementResponseDtoAudienceEnum_CUSTOMERS;
  @BuiltValueEnumConst(wireName: r'DRIVERS')
  static const DispatchAnnouncementResponseDtoAudienceEnum DRIVERS = _$dispatchAnnouncementResponseDtoAudienceEnum_DRIVERS;
  @BuiltValueEnumConst(wireName: r'VENDORS')
  static const DispatchAnnouncementResponseDtoAudienceEnum VENDORS = _$dispatchAnnouncementResponseDtoAudienceEnum_VENDORS;
  @BuiltValueEnumConst(wireName: r'ADMINS')
  static const DispatchAnnouncementResponseDtoAudienceEnum ADMINS = _$dispatchAnnouncementResponseDtoAudienceEnum_ADMINS;
  @BuiltValueEnumConst(wireName: r'ALL')
  static const DispatchAnnouncementResponseDtoAudienceEnum ALL = _$dispatchAnnouncementResponseDtoAudienceEnum_ALL;

  static Serializer<DispatchAnnouncementResponseDtoAudienceEnum> get serializer => _$dispatchAnnouncementResponseDtoAudienceEnumSerializer;

  const DispatchAnnouncementResponseDtoAudienceEnum._(String name): super(name);

  static BuiltSet<DispatchAnnouncementResponseDtoAudienceEnum> get values => _$dispatchAnnouncementResponseDtoAudienceEnumValues;
  static DispatchAnnouncementResponseDtoAudienceEnum valueOf(String name) => _$dispatchAnnouncementResponseDtoAudienceEnumValueOf(name);
}

