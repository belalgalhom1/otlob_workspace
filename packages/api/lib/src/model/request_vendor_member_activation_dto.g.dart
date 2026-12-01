// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'request_vendor_member_activation_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RequestVendorMemberActivationDto
    extends RequestVendorMemberActivationDto {
  @override
  final String email;

  factory _$RequestVendorMemberActivationDto([
    void Function(RequestVendorMemberActivationDtoBuilder)? updates,
  ]) => (RequestVendorMemberActivationDtoBuilder()..update(updates))._build();

  _$RequestVendorMemberActivationDto._({required this.email}) : super._();
  @override
  RequestVendorMemberActivationDto rebuild(
    void Function(RequestVendorMemberActivationDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  RequestVendorMemberActivationDtoBuilder toBuilder() =>
      RequestVendorMemberActivationDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RequestVendorMemberActivationDto && email == other.email;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'RequestVendorMemberActivationDto',
    )..add('email', email)).toString();
  }
}

class RequestVendorMemberActivationDtoBuilder
    implements
        Builder<
          RequestVendorMemberActivationDto,
          RequestVendorMemberActivationDtoBuilder
        > {
  _$RequestVendorMemberActivationDto? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  RequestVendorMemberActivationDtoBuilder() {
    RequestVendorMemberActivationDto._defaults(this);
  }

  RequestVendorMemberActivationDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RequestVendorMemberActivationDto other) {
    _$v = other as _$RequestVendorMemberActivationDto;
  }

  @override
  void update(void Function(RequestVendorMemberActivationDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RequestVendorMemberActivationDto build() => _build();

  _$RequestVendorMemberActivationDto _build() {
    final _$result =
        _$v ??
        _$RequestVendorMemberActivationDto._(
          email: BuiltValueNullFieldError.checkNotNull(
            email,
            r'RequestVendorMemberActivationDto',
            'email',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
