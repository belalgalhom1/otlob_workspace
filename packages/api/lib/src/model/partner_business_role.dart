//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'partner_business_role.g.dart';

class PartnerBusinessRole extends EnumClass {

  @BuiltValueEnumConst(wireName: r'OWNER')
  static const PartnerBusinessRole OWNER = _$OWNER;
  @BuiltValueEnumConst(wireName: r'MANAGER')
  static const PartnerBusinessRole MANAGER = _$MANAGER;
  @BuiltValueEnumConst(wireName: r'OPERATIONS')
  static const PartnerBusinessRole OPERATIONS = _$OPERATIONS;
  @BuiltValueEnumConst(wireName: r'MARKETING')
  static const PartnerBusinessRole MARKETING = _$MARKETING;
  @BuiltValueEnumConst(wireName: r'OTHER')
  static const PartnerBusinessRole OTHER = _$OTHER;

  static Serializer<PartnerBusinessRole> get serializer => _$partnerBusinessRoleSerializer;

  const PartnerBusinessRole._(String name): super(name);

  static BuiltSet<PartnerBusinessRole> get values => _$values;
  static PartnerBusinessRole valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class PartnerBusinessRoleMixin = Object with _$PartnerBusinessRoleMixin;

