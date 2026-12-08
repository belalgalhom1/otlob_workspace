// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dispatch_announcement_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnum_CUSTOMERS =
    const DispatchAnnouncementResponseDtoAudienceEnum._('CUSTOMERS');
const DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnum_DRIVERS =
    const DispatchAnnouncementResponseDtoAudienceEnum._('DRIVERS');
const DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnum_VENDORS =
    const DispatchAnnouncementResponseDtoAudienceEnum._('VENDORS');
const DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnum_ADMINS =
    const DispatchAnnouncementResponseDtoAudienceEnum._('ADMINS');
const DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnum_ALL =
    const DispatchAnnouncementResponseDtoAudienceEnum._('ALL');

DispatchAnnouncementResponseDtoAudienceEnum
_$dispatchAnnouncementResponseDtoAudienceEnumValueOf(String name) {
  switch (name) {
    case 'CUSTOMERS':
      return _$dispatchAnnouncementResponseDtoAudienceEnum_CUSTOMERS;
    case 'DRIVERS':
      return _$dispatchAnnouncementResponseDtoAudienceEnum_DRIVERS;
    case 'VENDORS':
      return _$dispatchAnnouncementResponseDtoAudienceEnum_VENDORS;
    case 'ADMINS':
      return _$dispatchAnnouncementResponseDtoAudienceEnum_ADMINS;
    case 'ALL':
      return _$dispatchAnnouncementResponseDtoAudienceEnum_ALL;
    default:
      throw ArgumentError(name);
  }
}

final BuiltSet<DispatchAnnouncementResponseDtoAudienceEnum>
_$dispatchAnnouncementResponseDtoAudienceEnumValues =
    BuiltSet<DispatchAnnouncementResponseDtoAudienceEnum>(
      const <DispatchAnnouncementResponseDtoAudienceEnum>[
        _$dispatchAnnouncementResponseDtoAudienceEnum_CUSTOMERS,
        _$dispatchAnnouncementResponseDtoAudienceEnum_DRIVERS,
        _$dispatchAnnouncementResponseDtoAudienceEnum_VENDORS,
        _$dispatchAnnouncementResponseDtoAudienceEnum_ADMINS,
        _$dispatchAnnouncementResponseDtoAudienceEnum_ALL,
      ],
    );

Serializer<DispatchAnnouncementResponseDtoAudienceEnum>
_$dispatchAnnouncementResponseDtoAudienceEnumSerializer =
    _$DispatchAnnouncementResponseDtoAudienceEnumSerializer();

class _$DispatchAnnouncementResponseDtoAudienceEnumSerializer
    implements
        PrimitiveSerializer<DispatchAnnouncementResponseDtoAudienceEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'CUSTOMERS': 'CUSTOMERS',
    'DRIVERS': 'DRIVERS',
    'VENDORS': 'VENDORS',
    'ADMINS': 'ADMINS',
    'ALL': 'ALL',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'CUSTOMERS': 'CUSTOMERS',
    'DRIVERS': 'DRIVERS',
    'VENDORS': 'VENDORS',
    'ADMINS': 'ADMINS',
    'ALL': 'ALL',
  };

  @override
  final Iterable<Type> types = const <Type>[
    DispatchAnnouncementResponseDtoAudienceEnum,
  ];
  @override
  final String wireName = 'DispatchAnnouncementResponseDtoAudienceEnum';

  @override
  Object serialize(
    Serializers serializers,
    DispatchAnnouncementResponseDtoAudienceEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  DispatchAnnouncementResponseDtoAudienceEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => DispatchAnnouncementResponseDtoAudienceEnum.valueOf(
    _fromWire[serialized] ?? (serialized is String ? serialized : ''),
  );
}

class _$DispatchAnnouncementResponseDto
    extends DispatchAnnouncementResponseDto {
  @override
  final bool success;
  @override
  final bool queued;
  @override
  final DispatchAnnouncementResponseDtoAudienceEnum audience;

  factory _$DispatchAnnouncementResponseDto([
    void Function(DispatchAnnouncementResponseDtoBuilder)? updates,
  ]) => (DispatchAnnouncementResponseDtoBuilder()..update(updates))._build();

  _$DispatchAnnouncementResponseDto._({
    required this.success,
    required this.queued,
    required this.audience,
  }) : super._();
  @override
  DispatchAnnouncementResponseDto rebuild(
    void Function(DispatchAnnouncementResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  DispatchAnnouncementResponseDtoBuilder toBuilder() =>
      DispatchAnnouncementResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is DispatchAnnouncementResponseDto &&
        success == other.success &&
        queued == other.queued &&
        audience == other.audience;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, success.hashCode);
    _$hash = $jc(_$hash, queued.hashCode);
    _$hash = $jc(_$hash, audience.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'DispatchAnnouncementResponseDto')
          ..add('success', success)
          ..add('queued', queued)
          ..add('audience', audience))
        .toString();
  }
}

class DispatchAnnouncementResponseDtoBuilder
    implements
        Builder<
          DispatchAnnouncementResponseDto,
          DispatchAnnouncementResponseDtoBuilder
        > {
  _$DispatchAnnouncementResponseDto? _$v;

  bool? _success;
  bool? get success => _$this._success;
  set success(bool? success) => _$this._success = success;

  bool? _queued;
  bool? get queued => _$this._queued;
  set queued(bool? queued) => _$this._queued = queued;

  DispatchAnnouncementResponseDtoAudienceEnum? _audience;
  DispatchAnnouncementResponseDtoAudienceEnum? get audience => _$this._audience;
  set audience(DispatchAnnouncementResponseDtoAudienceEnum? audience) =>
      _$this._audience = audience;

  DispatchAnnouncementResponseDtoBuilder() {
    DispatchAnnouncementResponseDto._defaults(this);
  }

  DispatchAnnouncementResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _success = $v.success;
      _queued = $v.queued;
      _audience = $v.audience;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(DispatchAnnouncementResponseDto other) {
    _$v = other as _$DispatchAnnouncementResponseDto;
  }

  @override
  void update(void Function(DispatchAnnouncementResponseDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  DispatchAnnouncementResponseDto build() => _build();

  _$DispatchAnnouncementResponseDto _build() {
    final _$result =
        _$v ??
        _$DispatchAnnouncementResponseDto._(
          success: BuiltValueNullFieldError.checkNotNull(
            success,
            r'DispatchAnnouncementResponseDto',
            'success',
          ),
          queued: BuiltValueNullFieldError.checkNotNull(
            queued,
            r'DispatchAnnouncementResponseDto',
            'queued',
          ),
          audience: BuiltValueNullFieldError.checkNotNull(
            audience,
            r'DispatchAnnouncementResponseDto',
            'audience',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
