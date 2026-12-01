// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'complete_vendor_member_activation_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CompleteVendorMemberActivationDto
    extends CompleteVendorMemberActivationDto {
  @override
  final String email;
  @override
  final String code;
  @override
  final String name;
  @override
  final String password;

  factory _$CompleteVendorMemberActivationDto([
    void Function(CompleteVendorMemberActivationDtoBuilder)? updates,
  ]) => (CompleteVendorMemberActivationDtoBuilder()..update(updates))._build();

  _$CompleteVendorMemberActivationDto._({
    required this.email,
    required this.code,
    required this.name,
    required this.password,
  }) : super._();
  @override
  CompleteVendorMemberActivationDto rebuild(
    void Function(CompleteVendorMemberActivationDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  CompleteVendorMemberActivationDtoBuilder toBuilder() =>
      CompleteVendorMemberActivationDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CompleteVendorMemberActivationDto &&
        email == other.email &&
        code == other.code &&
        name == other.name &&
        password == other.password;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, password.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CompleteVendorMemberActivationDto')
          ..add('email', email)
          ..add('code', code)
          ..add('name', name)
          ..add('password', password))
        .toString();
  }
}

class CompleteVendorMemberActivationDtoBuilder
    implements
        Builder<
          CompleteVendorMemberActivationDto,
          CompleteVendorMemberActivationDtoBuilder
        > {
  _$CompleteVendorMemberActivationDto? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  String? _password;
  String? get password => _$this._password;
  set password(String? password) => _$this._password = password;

  CompleteVendorMemberActivationDtoBuilder() {
    CompleteVendorMemberActivationDto._defaults(this);
  }

  CompleteVendorMemberActivationDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _code = $v.code;
      _name = $v.name;
      _password = $v.password;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CompleteVendorMemberActivationDto other) {
    _$v = other as _$CompleteVendorMemberActivationDto;
  }

  @override
  void update(
    void Function(CompleteVendorMemberActivationDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  CompleteVendorMemberActivationDto build() => _build();

  _$CompleteVendorMemberActivationDto _build() {
    final _$result =
        _$v ??
        _$CompleteVendorMemberActivationDto._(
          email: BuiltValueNullFieldError.checkNotNull(
            email,
            r'CompleteVendorMemberActivationDto',
            'email',
          ),
          code: BuiltValueNullFieldError.checkNotNull(
            code,
            r'CompleteVendorMemberActivationDto',
            'code',
          ),
          name: BuiltValueNullFieldError.checkNotNull(
            name,
            r'CompleteVendorMemberActivationDto',
            'name',
          ),
          password: BuiltValueNullFieldError.checkNotNull(
            password,
            r'CompleteVendorMemberActivationDto',
            'password',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
