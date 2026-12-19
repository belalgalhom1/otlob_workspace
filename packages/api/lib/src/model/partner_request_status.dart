//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'partner_request_status.g.dart';

class PartnerRequestStatus extends EnumClass {

  @BuiltValueEnumConst(wireName: r'PENDING')
  static const PartnerRequestStatus PENDING = _$PENDING;
  @BuiltValueEnumConst(wireName: r'CONTACTED')
  static const PartnerRequestStatus CONTACTED = _$CONTACTED;
  @BuiltValueEnumConst(wireName: r'APPROVED')
  static const PartnerRequestStatus APPROVED = _$APPROVED;
  @BuiltValueEnumConst(wireName: r'REJECTED')
  static const PartnerRequestStatus REJECTED = _$REJECTED;

  static Serializer<PartnerRequestStatus> get serializer => _$partnerRequestStatusSerializer;

  const PartnerRequestStatus._(String name): super(name);

  static BuiltSet<PartnerRequestStatus> get values => _$values;
  static PartnerRequestStatus valueOf(String name) => _$valueOf(name);
}

/// Optionally, enum_class can generate a mixin to go with your enum for use
/// with Angular. It exposes your enum constants as getters. So, if you mix it
/// in to your Dart component class, the values become available to the
/// corresponding Angular template.
///
/// Trigger mixin generation by writing a line like this one next to your enum.
abstract class PartnerRequestStatusMixin = Object with _$PartnerRequestStatusMixin;

