//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'add_vendor_member_dto.g.dart';

/// AddVendorMemberDto
///
/// Properties:
/// * [userId] 
/// * [email] 
/// * [phone] 
/// * [role] 
/// * [branchId] 
/// * [title] 
/// * [titleAr] 
@BuiltValue()
abstract class AddVendorMemberDto implements Built<AddVendorMemberDto, AddVendorMemberDtoBuilder> {
  @BuiltValueField(wireName: r'userId')
  String? get userId;

  @BuiltValueField(wireName: r'email')
  String? get email;

  @BuiltValueField(wireName: r'phone')
  String? get phone;

  @BuiltValueField(wireName: r'role')
  AddVendorMemberDtoRoleEnum get role;
  // enum roleEnum {  OWNER,  MANAGER,  STAFF,  };

  @BuiltValueField(wireName: r'branchId')
  String? get branchId;

  @BuiltValueField(wireName: r'title')
  String? get title;

  @BuiltValueField(wireName: r'titleAr')
  String? get titleAr;

  AddVendorMemberDto._();

  factory AddVendorMemberDto([void updates(AddVendorMemberDtoBuilder b)]) = _$AddVendorMemberDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AddVendorMemberDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AddVendorMemberDto> get serializer => _$AddVendorMemberDtoSerializer();
}

class _$AddVendorMemberDtoSerializer implements PrimitiveSerializer<AddVendorMemberDto> {
  @override
  final Iterable<Type> types = const [AddVendorMemberDto, _$AddVendorMemberDto];

  @override
  final String wireName = r'AddVendorMemberDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AddVendorMemberDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.userId != null) {
      yield r'userId';
      yield serializers.serialize(
        object.userId,
        specifiedType: const FullType(String),
      );
    }
    if (object.email != null) {
      yield r'email';
      yield serializers.serialize(
        object.email,
        specifiedType: const FullType(String),
      );
    }
    if (object.phone != null) {
      yield r'phone';
      yield serializers.serialize(
        object.phone,
        specifiedType: const FullType(String),
      );
    }
    yield r'role';
    yield serializers.serialize(
      object.role,
      specifiedType: const FullType(AddVendorMemberDtoRoleEnum),
    );
    if (object.branchId != null) {
      yield r'branchId';
      yield serializers.serialize(
        object.branchId,
        specifiedType: const FullType.nullable(String),
      );
    }
    if (object.title != null) {
      yield r'title';
      yield serializers.serialize(
        object.title,
        specifiedType: const FullType.nullable(String),
      );
    }
    if (object.titleAr != null) {
      yield r'titleAr';
      yield serializers.serialize(
        object.titleAr,
        specifiedType: const FullType.nullable(String),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    AddVendorMemberDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AddVendorMemberDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'userId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.userId = valueDes;
          break;
        case r'email':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.email = valueDes;
          break;
        case r'phone':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.phone = valueDes;
          break;
        case r'role':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(AddVendorMemberDtoRoleEnum),
          ) as AddVendorMemberDtoRoleEnum;
          result.role = valueDes;
          break;
        case r'branchId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.branchId = valueDes;
          break;
        case r'title':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.title = valueDes;
          break;
        case r'titleAr':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.titleAr = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AddVendorMemberDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AddVendorMemberDtoBuilder();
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

class AddVendorMemberDtoRoleEnum extends EnumClass {

  @BuiltValueEnumConst(wireName: r'OWNER')
  static const AddVendorMemberDtoRoleEnum OWNER = _$addVendorMemberDtoRoleEnum_OWNER;
  @BuiltValueEnumConst(wireName: r'MANAGER')
  static const AddVendorMemberDtoRoleEnum MANAGER = _$addVendorMemberDtoRoleEnum_MANAGER;
  @BuiltValueEnumConst(wireName: r'STAFF')
  static const AddVendorMemberDtoRoleEnum STAFF = _$addVendorMemberDtoRoleEnum_STAFF;

  static Serializer<AddVendorMemberDtoRoleEnum> get serializer => _$addVendorMemberDtoRoleEnumSerializer;

  const AddVendorMemberDtoRoleEnum._(String name): super(name);

  static BuiltSet<AddVendorMemberDtoRoleEnum> get values => _$addVendorMemberDtoRoleEnumValues;
  static AddVendorMemberDtoRoleEnum valueOf(String name) => _$addVendorMemberDtoRoleEnumValueOf(name);
}

