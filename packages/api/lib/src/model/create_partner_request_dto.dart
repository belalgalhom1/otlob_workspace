//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/partner_business_role.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'create_partner_request_dto.g.dart';

/// CreatePartnerRequestDto
///
/// Properties:
/// * [businessName] 
/// * [firstName] 
/// * [lastName] 
/// * [businessType] - Business vertical / category name
/// * [verticalId] - Optional VendorVertical ID when chosen from active verticals
/// * [branchesCount] 
/// * [roleInBusiness] 
/// * [hasTradeLicense] - Whether the business currently holds a trade license
/// * [email] 
/// * [mobileNumber] 
/// * [storeLandline] 
/// * [whatsappUpdates] 
/// * [notes] 
@BuiltValue()
abstract class CreatePartnerRequestDto implements Built<CreatePartnerRequestDto, CreatePartnerRequestDtoBuilder> {
  @BuiltValueField(wireName: r'businessName')
  String get businessName;

  @BuiltValueField(wireName: r'firstName')
  String get firstName;

  @BuiltValueField(wireName: r'lastName')
  String get lastName;

  /// Business vertical / category name
  @BuiltValueField(wireName: r'businessType')
  String get businessType;

  /// Optional VendorVertical ID when chosen from active verticals
  @BuiltValueField(wireName: r'verticalId')
  String? get verticalId;

  @BuiltValueField(wireName: r'branchesCount')
  num get branchesCount;

  @BuiltValueField(wireName: r'roleInBusiness')
  PartnerBusinessRole get roleInBusiness;
  // enum roleInBusinessEnum {  OWNER,  MANAGER,  OPERATIONS,  MARKETING,  OTHER,  };

  /// Whether the business currently holds a trade license
  @BuiltValueField(wireName: r'hasTradeLicense')
  bool get hasTradeLicense;

  @BuiltValueField(wireName: r'email')
  String get email;

  @BuiltValueField(wireName: r'mobileNumber')
  String get mobileNumber;

  @BuiltValueField(wireName: r'storeLandline')
  String? get storeLandline;

  @BuiltValueField(wireName: r'whatsappUpdates')
  bool? get whatsappUpdates;

  @BuiltValueField(wireName: r'notes')
  String? get notes;

  CreatePartnerRequestDto._();

  factory CreatePartnerRequestDto([void updates(CreatePartnerRequestDtoBuilder b)]) = _$CreatePartnerRequestDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CreatePartnerRequestDtoBuilder b) => b
      ..branchesCount = 1
      ..whatsappUpdates = false;

  @BuiltValueSerializer(custom: true)
  static Serializer<CreatePartnerRequestDto> get serializer => _$CreatePartnerRequestDtoSerializer();
}

class _$CreatePartnerRequestDtoSerializer implements PrimitiveSerializer<CreatePartnerRequestDto> {
  @override
  final Iterable<Type> types = const [CreatePartnerRequestDto, _$CreatePartnerRequestDto];

  @override
  final String wireName = r'CreatePartnerRequestDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CreatePartnerRequestDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'businessName';
    yield serializers.serialize(
      object.businessName,
      specifiedType: const FullType(String),
    );
    yield r'firstName';
    yield serializers.serialize(
      object.firstName,
      specifiedType: const FullType(String),
    );
    yield r'lastName';
    yield serializers.serialize(
      object.lastName,
      specifiedType: const FullType(String),
    );
    yield r'businessType';
    yield serializers.serialize(
      object.businessType,
      specifiedType: const FullType(String),
    );
    if (object.verticalId != null) {
      yield r'verticalId';
      yield serializers.serialize(
        object.verticalId,
        specifiedType: const FullType(String),
      );
    }
    yield r'branchesCount';
    yield serializers.serialize(
      object.branchesCount,
      specifiedType: const FullType(num),
    );
    yield r'roleInBusiness';
    yield serializers.serialize(
      object.roleInBusiness,
      specifiedType: const FullType(PartnerBusinessRole),
    );
    yield r'hasTradeLicense';
    yield serializers.serialize(
      object.hasTradeLicense,
      specifiedType: const FullType(bool),
    );
    yield r'email';
    yield serializers.serialize(
      object.email,
      specifiedType: const FullType(String),
    );
    yield r'mobileNumber';
    yield serializers.serialize(
      object.mobileNumber,
      specifiedType: const FullType(String),
    );
    if (object.storeLandline != null) {
      yield r'storeLandline';
      yield serializers.serialize(
        object.storeLandline,
        specifiedType: const FullType(String),
      );
    }
    if (object.whatsappUpdates != null) {
      yield r'whatsappUpdates';
      yield serializers.serialize(
        object.whatsappUpdates,
        specifiedType: const FullType(bool),
      );
    }
    if (object.notes != null) {
      yield r'notes';
      yield serializers.serialize(
        object.notes,
        specifiedType: const FullType(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    CreatePartnerRequestDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CreatePartnerRequestDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'businessName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.businessName = valueDes;
          break;
        case r'firstName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.firstName = valueDes;
          break;
        case r'lastName':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.lastName = valueDes;
          break;
        case r'businessType':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.businessType = valueDes;
          break;
        case r'verticalId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.verticalId = valueDes;
          break;
        case r'branchesCount':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.branchesCount = valueDes;
          break;
        case r'roleInBusiness':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PartnerBusinessRole),
          ) as PartnerBusinessRole;
          result.roleInBusiness = valueDes;
          break;
        case r'hasTradeLicense':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.hasTradeLicense = valueDes;
          break;
        case r'email':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.email = valueDes;
          break;
        case r'mobileNumber':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.mobileNumber = valueDes;
          break;
        case r'storeLandline':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.storeLandline = valueDes;
          break;
        case r'whatsappUpdates':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.whatsappUpdates = valueDes;
          break;
        case r'notes':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.notes = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CreatePartnerRequestDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CreatePartnerRequestDtoBuilder();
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

