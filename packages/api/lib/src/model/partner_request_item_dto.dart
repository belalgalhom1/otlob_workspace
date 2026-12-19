//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/partner_request_status.dart';
import 'package:api/src/model/partner_request_applicant_dto.dart';
import 'package:api/src/model/partner_business_role.dart';
import 'package:api/src/model/partner_request_reviewer_dto.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'partner_request_item_dto.g.dart';

/// PartnerRequestItemDto
///
/// Properties:
/// * [id] 
/// * [userId] 
/// * [businessName] 
/// * [firstName] 
/// * [lastName] 
/// * [businessType] 
/// * [verticalId] 
/// * [branchesCount] 
/// * [roleInBusiness] 
/// * [hasTradeLicense] 
/// * [email] 
/// * [mobileNumber] 
/// * [storeLandline] 
/// * [whatsappUpdates] 
/// * [notes] 
/// * [status] 
/// * [adminNotes] 
/// * [reviewedById] 
/// * [reviewedAt] 
/// * [createdAt] 
/// * [updatedAt] 
/// * [applicant] 
/// * [reviewer] 
@BuiltValue()
abstract class PartnerRequestItemDto implements Built<PartnerRequestItemDto, PartnerRequestItemDtoBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'userId')
  String get userId;

  @BuiltValueField(wireName: r'businessName')
  String get businessName;

  @BuiltValueField(wireName: r'firstName')
  String get firstName;

  @BuiltValueField(wireName: r'lastName')
  String get lastName;

  @BuiltValueField(wireName: r'businessType')
  String get businessType;

  @BuiltValueField(wireName: r'verticalId')
  String? get verticalId;

  @BuiltValueField(wireName: r'branchesCount')
  num get branchesCount;

  @BuiltValueField(wireName: r'roleInBusiness')
  PartnerBusinessRole get roleInBusiness;
  // enum roleInBusinessEnum {  OWNER,  MANAGER,  OPERATIONS,  MARKETING,  OTHER,  };

  @BuiltValueField(wireName: r'hasTradeLicense')
  bool get hasTradeLicense;

  @BuiltValueField(wireName: r'email')
  String get email;

  @BuiltValueField(wireName: r'mobileNumber')
  String get mobileNumber;

  @BuiltValueField(wireName: r'storeLandline')
  String? get storeLandline;

  @BuiltValueField(wireName: r'whatsappUpdates')
  bool get whatsappUpdates;

  @BuiltValueField(wireName: r'notes')
  String? get notes;

  @BuiltValueField(wireName: r'status')
  PartnerRequestStatus get status;
  // enum statusEnum {  PENDING,  CONTACTED,  APPROVED,  REJECTED,  };

  @BuiltValueField(wireName: r'adminNotes')
  String? get adminNotes;

  @BuiltValueField(wireName: r'reviewedById')
  String? get reviewedById;

  @BuiltValueField(wireName: r'reviewedAt')
  DateTime? get reviewedAt;

  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'updatedAt')
  DateTime get updatedAt;

  @BuiltValueField(wireName: r'applicant')
  PartnerRequestApplicantDto? get applicant;

  @BuiltValueField(wireName: r'reviewer')
  PartnerRequestReviewerDto? get reviewer;

  PartnerRequestItemDto._();

  factory PartnerRequestItemDto([void updates(PartnerRequestItemDtoBuilder b)]) = _$PartnerRequestItemDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PartnerRequestItemDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PartnerRequestItemDto> get serializer => _$PartnerRequestItemDtoSerializer();
}

class _$PartnerRequestItemDtoSerializer implements PrimitiveSerializer<PartnerRequestItemDto> {
  @override
  final Iterable<Type> types = const [PartnerRequestItemDto, _$PartnerRequestItemDto];

  @override
  final String wireName = r'PartnerRequestItemDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PartnerRequestItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(
      object.id,
      specifiedType: const FullType(String),
    );
    yield r'userId';
    yield serializers.serialize(
      object.userId,
      specifiedType: const FullType(String),
    );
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
        specifiedType: const FullType.nullable(String),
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
        specifiedType: const FullType.nullable(String),
      );
    }
    yield r'whatsappUpdates';
    yield serializers.serialize(
      object.whatsappUpdates,
      specifiedType: const FullType(bool),
    );
    if (object.notes != null) {
      yield r'notes';
      yield serializers.serialize(
        object.notes,
        specifiedType: const FullType.nullable(String),
      );
    }
    yield r'status';
    yield serializers.serialize(
      object.status,
      specifiedType: const FullType(PartnerRequestStatus),
    );
    if (object.adminNotes != null) {
      yield r'adminNotes';
      yield serializers.serialize(
        object.adminNotes,
        specifiedType: const FullType.nullable(String),
      );
    }
    if (object.reviewedById != null) {
      yield r'reviewedById';
      yield serializers.serialize(
        object.reviewedById,
        specifiedType: const FullType.nullable(String),
      );
    }
    if (object.reviewedAt != null) {
      yield r'reviewedAt';
      yield serializers.serialize(
        object.reviewedAt,
        specifiedType: const FullType.nullable(DateTime),
      );
    }
    yield r'createdAt';
    yield serializers.serialize(
      object.createdAt,
      specifiedType: const FullType(DateTime),
    );
    yield r'updatedAt';
    yield serializers.serialize(
      object.updatedAt,
      specifiedType: const FullType(DateTime),
    );
    if (object.applicant != null) {
      yield r'applicant';
      yield serializers.serialize(
        object.applicant,
        specifiedType: const FullType.nullable(PartnerRequestApplicantDto),
      );
    }
    if (object.reviewer != null) {
      yield r'reviewer';
      yield serializers.serialize(
        object.reviewer,
        specifiedType: const FullType.nullable(PartnerRequestReviewerDto),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PartnerRequestItemDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PartnerRequestItemDtoBuilder result,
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
        case r'userId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.userId = valueDes;
          break;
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
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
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
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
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
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.notes = valueDes;
          break;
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
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.adminNotes = valueDes;
          break;
        case r'reviewedById':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.reviewedById = valueDes;
          break;
        case r'reviewedAt':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(DateTime),
          ) as DateTime?;
          if (valueDes == null) continue;
          result.reviewedAt = valueDes;
          break;
        case r'createdAt':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(DateTime),
          ) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'updatedAt':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(DateTime),
          ) as DateTime;
          result.updatedAt = valueDes;
          break;
        case r'applicant':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PartnerRequestApplicantDto),
          ) as PartnerRequestApplicantDto?;
          if (valueDes == null) continue;
          result.applicant.replace(valueDes);
          break;
        case r'reviewer':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(PartnerRequestReviewerDto),
          ) as PartnerRequestReviewerDto?;
          if (valueDes == null) continue;
          result.reviewer.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PartnerRequestItemDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PartnerRequestItemDtoBuilder();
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

