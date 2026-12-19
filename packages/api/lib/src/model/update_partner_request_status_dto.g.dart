// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'update_partner_request_status_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$UpdatePartnerRequestStatusDto extends UpdatePartnerRequestStatusDto {
  @override
  final PartnerRequestStatus status;
  @override
  final String? adminNotes;

  factory _$UpdatePartnerRequestStatusDto([
    void Function(UpdatePartnerRequestStatusDtoBuilder)? updates,
  ]) => (UpdatePartnerRequestStatusDtoBuilder()..update(updates))._build();

  _$UpdatePartnerRequestStatusDto._({required this.status, this.adminNotes})
    : super._();
  @override
  UpdatePartnerRequestStatusDto rebuild(
    void Function(UpdatePartnerRequestStatusDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  UpdatePartnerRequestStatusDtoBuilder toBuilder() =>
      UpdatePartnerRequestStatusDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is UpdatePartnerRequestStatusDto &&
        status == other.status &&
        adminNotes == other.adminNotes;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, status.hashCode);
    _$hash = $jc(_$hash, adminNotes.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'UpdatePartnerRequestStatusDto')
          ..add('status', status)
          ..add('adminNotes', adminNotes))
        .toString();
  }
}

class UpdatePartnerRequestStatusDtoBuilder
    implements
        Builder<
          UpdatePartnerRequestStatusDto,
          UpdatePartnerRequestStatusDtoBuilder
        > {
  _$UpdatePartnerRequestStatusDto? _$v;

  PartnerRequestStatus? _status;
  PartnerRequestStatus? get status => _$this._status;
  set status(PartnerRequestStatus? status) => _$this._status = status;

  String? _adminNotes;
  String? get adminNotes => _$this._adminNotes;
  set adminNotes(String? adminNotes) => _$this._adminNotes = adminNotes;

  UpdatePartnerRequestStatusDtoBuilder() {
    UpdatePartnerRequestStatusDto._defaults(this);
  }

  UpdatePartnerRequestStatusDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _status = $v.status;
      _adminNotes = $v.adminNotes;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(UpdatePartnerRequestStatusDto other) {
    _$v = other as _$UpdatePartnerRequestStatusDto;
  }

  @override
  void update(void Function(UpdatePartnerRequestStatusDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  UpdatePartnerRequestStatusDto build() => _build();

  _$UpdatePartnerRequestStatusDto _build() {
    final _$result =
        _$v ??
        _$UpdatePartnerRequestStatusDto._(
          status: BuiltValueNullFieldError.checkNotNull(
            status,
            r'UpdatePartnerRequestStatusDto',
            'status',
          ),
          adminNotes: adminNotes,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
