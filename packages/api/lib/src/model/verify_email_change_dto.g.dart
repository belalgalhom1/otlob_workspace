// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'verify_email_change_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$VerifyEmailChangeDto extends VerifyEmailChangeDto {
  @override
  final String newEmail;
  @override
  final String code;

  factory _$VerifyEmailChangeDto([
    void Function(VerifyEmailChangeDtoBuilder)? updates,
  ]) => (VerifyEmailChangeDtoBuilder()..update(updates))._build();

  _$VerifyEmailChangeDto._({required this.newEmail, required this.code})
    : super._();
  @override
  VerifyEmailChangeDto rebuild(
    void Function(VerifyEmailChangeDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  VerifyEmailChangeDtoBuilder toBuilder() =>
      VerifyEmailChangeDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is VerifyEmailChangeDto &&
        newEmail == other.newEmail &&
        code == other.code;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, newEmail.hashCode);
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'VerifyEmailChangeDto')
          ..add('newEmail', newEmail)
          ..add('code', code))
        .toString();
  }
}

class VerifyEmailChangeDtoBuilder
    implements Builder<VerifyEmailChangeDto, VerifyEmailChangeDtoBuilder> {
  _$VerifyEmailChangeDto? _$v;

  String? _newEmail;
  String? get newEmail => _$this._newEmail;
  set newEmail(String? newEmail) => _$this._newEmail = newEmail;

  String? _code;
  String? get code => _$this._code;
  set code(String? code) => _$this._code = code;

  VerifyEmailChangeDtoBuilder() {
    VerifyEmailChangeDto._defaults(this);
  }

  VerifyEmailChangeDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _newEmail = $v.newEmail;
      _code = $v.code;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(VerifyEmailChangeDto other) {
    _$v = other as _$VerifyEmailChangeDto;
  }

  @override
  void update(void Function(VerifyEmailChangeDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  VerifyEmailChangeDto build() => _build();

  _$VerifyEmailChangeDto _build() {
    final _$result =
        _$v ??
        _$VerifyEmailChangeDto._(
          newEmail: BuiltValueNullFieldError.checkNotNull(
            newEmail,
            r'VerifyEmailChangeDto',
            'newEmail',
          ),
          code: BuiltValueNullFieldError.checkNotNull(
            code,
            r'VerifyEmailChangeDto',
            'code',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
