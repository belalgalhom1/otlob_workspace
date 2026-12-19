// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'partner_request_status.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PartnerRequestStatus _$PENDING = const PartnerRequestStatus._('PENDING');
const PartnerRequestStatus _$CONTACTED = const PartnerRequestStatus._(
  'CONTACTED',
);
const PartnerRequestStatus _$APPROVED = const PartnerRequestStatus._(
  'APPROVED',
);
const PartnerRequestStatus _$REJECTED = const PartnerRequestStatus._(
  'REJECTED',
);

PartnerRequestStatus _$valueOf(String name) {
  switch (name) {
    case 'PENDING':
      return _$PENDING;
    case 'CONTACTED':
      return _$CONTACTED;
    case 'APPROVED':
      return _$APPROVED;
    case 'REJECTED':
      return _$REJECTED;
    default:
      throw ArgumentError(name);
  }
}

final BuiltSet<PartnerRequestStatus> _$values = BuiltSet<PartnerRequestStatus>(
  const <PartnerRequestStatus>[_$PENDING, _$CONTACTED, _$APPROVED, _$REJECTED],
);

class _$PartnerRequestStatusMeta {
  const _$PartnerRequestStatusMeta();
  PartnerRequestStatus get PENDING => _$PENDING;
  PartnerRequestStatus get CONTACTED => _$CONTACTED;
  PartnerRequestStatus get APPROVED => _$APPROVED;
  PartnerRequestStatus get REJECTED => _$REJECTED;
  PartnerRequestStatus valueOf(String name) => _$valueOf(name);
  BuiltSet<PartnerRequestStatus> get values => _$values;
}

mixin _$PartnerRequestStatusMixin {
  // ignore: non_constant_identifier_names
  _$PartnerRequestStatusMeta get PartnerRequestStatus =>
      const _$PartnerRequestStatusMeta();
}

Serializer<PartnerRequestStatus> _$partnerRequestStatusSerializer =
    _$PartnerRequestStatusSerializer();

class _$PartnerRequestStatusSerializer
    implements PrimitiveSerializer<PartnerRequestStatus> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'PENDING': 'PENDING',
    'CONTACTED': 'CONTACTED',
    'APPROVED': 'APPROVED',
    'REJECTED': 'REJECTED',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'PENDING': 'PENDING',
    'CONTACTED': 'CONTACTED',
    'APPROVED': 'APPROVED',
    'REJECTED': 'REJECTED',
  };

  @override
  final Iterable<Type> types = const <Type>[PartnerRequestStatus];
  @override
  final String wireName = 'PartnerRequestStatus';

  @override
  Object serialize(
    Serializers serializers,
    PartnerRequestStatus object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PartnerRequestStatus deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PartnerRequestStatus.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
