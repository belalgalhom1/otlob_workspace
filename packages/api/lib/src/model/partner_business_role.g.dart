// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'partner_business_role.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PartnerBusinessRole _$OWNER = const PartnerBusinessRole._('OWNER');
const PartnerBusinessRole _$MANAGER = const PartnerBusinessRole._('MANAGER');
const PartnerBusinessRole _$OPERATIONS = const PartnerBusinessRole._(
  'OPERATIONS',
);
const PartnerBusinessRole _$MARKETING = const PartnerBusinessRole._(
  'MARKETING',
);
const PartnerBusinessRole _$OTHER = const PartnerBusinessRole._('OTHER');

PartnerBusinessRole _$valueOf(String name) {
  switch (name) {
    case 'OWNER':
      return _$OWNER;
    case 'MANAGER':
      return _$MANAGER;
    case 'OPERATIONS':
      return _$OPERATIONS;
    case 'MARKETING':
      return _$MARKETING;
    case 'OTHER':
      return _$OTHER;
    default:
      throw ArgumentError(name);
  }
}

final BuiltSet<PartnerBusinessRole> _$values = BuiltSet<PartnerBusinessRole>(
  const <PartnerBusinessRole>[
    _$OWNER,
    _$MANAGER,
    _$OPERATIONS,
    _$MARKETING,
    _$OTHER,
  ],
);

class _$PartnerBusinessRoleMeta {
  const _$PartnerBusinessRoleMeta();
  PartnerBusinessRole get OWNER => _$OWNER;
  PartnerBusinessRole get MANAGER => _$MANAGER;
  PartnerBusinessRole get OPERATIONS => _$OPERATIONS;
  PartnerBusinessRole get MARKETING => _$MARKETING;
  PartnerBusinessRole get OTHER => _$OTHER;
  PartnerBusinessRole valueOf(String name) => _$valueOf(name);
  BuiltSet<PartnerBusinessRole> get values => _$values;
}

mixin _$PartnerBusinessRoleMixin {
  // ignore: non_constant_identifier_names
  _$PartnerBusinessRoleMeta get PartnerBusinessRole =>
      const _$PartnerBusinessRoleMeta();
}

Serializer<PartnerBusinessRole> _$partnerBusinessRoleSerializer =
    _$PartnerBusinessRoleSerializer();

class _$PartnerBusinessRoleSerializer
    implements PrimitiveSerializer<PartnerBusinessRole> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'OWNER': 'OWNER',
    'MANAGER': 'MANAGER',
    'OPERATIONS': 'OPERATIONS',
    'MARKETING': 'MARKETING',
    'OTHER': 'OTHER',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'OWNER': 'OWNER',
    'MANAGER': 'MANAGER',
    'OPERATIONS': 'OPERATIONS',
    'MARKETING': 'MARKETING',
    'OTHER': 'OTHER',
  };

  @override
  final Iterable<Type> types = const <Type>[PartnerBusinessRole];
  @override
  final String wireName = 'PartnerBusinessRole';

  @override
  Object serialize(
    Serializers serializers,
    PartnerBusinessRole object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PartnerBusinessRole deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PartnerBusinessRole.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
