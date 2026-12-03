// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'request_email_change_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RequestEmailChangeDto extends RequestEmailChangeDto {
  @override
  final String newEmail;
  @override
  final String? currentPassword;

  factory _$RequestEmailChangeDto([
    void Function(RequestEmailChangeDtoBuilder)? updates,
  ]) => (RequestEmailChangeDtoBuilder()..update(updates))._build();

  _$RequestEmailChangeDto._({required this.newEmail, this.currentPassword})
    : super._();
  @override
  RequestEmailChangeDto rebuild(
    void Function(RequestEmailChangeDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  RequestEmailChangeDtoBuilder toBuilder() =>
      RequestEmailChangeDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RequestEmailChangeDto &&
        newEmail == other.newEmail &&
        currentPassword == other.currentPassword;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, newEmail.hashCode);
    _$hash = $jc(_$hash, currentPassword.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'RequestEmailChangeDto')
          ..add('newEmail', newEmail)
          ..add('currentPassword', currentPassword))
        .toString();
  }
}

class RequestEmailChangeDtoBuilder
    implements Builder<RequestEmailChangeDto, RequestEmailChangeDtoBuilder> {
  _$RequestEmailChangeDto? _$v;

  String? _newEmail;
  String? get newEmail => _$this._newEmail;
  set newEmail(String? newEmail) => _$this._newEmail = newEmail;

  String? _currentPassword;
  String? get currentPassword => _$this._currentPassword;
  set currentPassword(String? currentPassword) =>
      _$this._currentPassword = currentPassword;

  RequestEmailChangeDtoBuilder() {
    RequestEmailChangeDto._defaults(this);
  }

  RequestEmailChangeDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _newEmail = $v.newEmail;
      _currentPassword = $v.currentPassword;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RequestEmailChangeDto other) {
    _$v = other as _$RequestEmailChangeDto;
  }

  @override
  void update(void Function(RequestEmailChangeDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RequestEmailChangeDto build() => _build();

  _$RequestEmailChangeDto _build() {
    final _$result =
        _$v ??
        _$RequestEmailChangeDto._(
          newEmail: BuiltValueNullFieldError.checkNotNull(
            newEmail,
            r'RequestEmailChangeDto',
            'newEmail',
          ),
          currentPassword: currentPassword,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
