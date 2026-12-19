// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'partner_request_applicant_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PartnerRequestApplicantDto extends PartnerRequestApplicantDto {
  @override
  final String id;
  @override
  final String name;
  @override
  final String? avatar;
  @override
  final String phone;
  @override
  final String email;

  factory _$PartnerRequestApplicantDto([
    void Function(PartnerRequestApplicantDtoBuilder)? updates,
  ]) => (PartnerRequestApplicantDtoBuilder()..update(updates))._build();

  _$PartnerRequestApplicantDto._({
    required this.id,
    required this.name,
    this.avatar,
    required this.phone,
    required this.email,
  }) : super._();
  @override
  PartnerRequestApplicantDto rebuild(
    void Function(PartnerRequestApplicantDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  PartnerRequestApplicantDtoBuilder toBuilder() =>
      PartnerRequestApplicantDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PartnerRequestApplicantDto &&
        id == other.id &&
        name == other.name &&
        avatar == other.avatar &&
        phone == other.phone &&
        email == other.email;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, avatar.hashCode);
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PartnerRequestApplicantDto')
          ..add('id', id)
          ..add('name', name)
          ..add('avatar', avatar)
          ..add('phone', phone)
          ..add('email', email))
        .toString();
  }
}

class PartnerRequestApplicantDtoBuilder
    implements
        Builder<PartnerRequestApplicantDto, PartnerRequestApplicantDtoBuilder> {
  _$PartnerRequestApplicantDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  String? _avatar;
  String? get avatar => _$this._avatar;
  set avatar(String? avatar) => _$this._avatar = avatar;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  PartnerRequestApplicantDtoBuilder() {
    PartnerRequestApplicantDto._defaults(this);
  }

  PartnerRequestApplicantDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _name = $v.name;
      _avatar = $v.avatar;
      _phone = $v.phone;
      _email = $v.email;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PartnerRequestApplicantDto other) {
    _$v = other as _$PartnerRequestApplicantDto;
  }

  @override
  void update(void Function(PartnerRequestApplicantDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PartnerRequestApplicantDto build() => _build();

  _$PartnerRequestApplicantDto _build() {
    final _$result =
        _$v ??
        _$PartnerRequestApplicantDto._(
          id: BuiltValueNullFieldError.checkNotNull(
            id,
            r'PartnerRequestApplicantDto',
            'id',
          ),
          name: BuiltValueNullFieldError.checkNotNull(
            name,
            r'PartnerRequestApplicantDto',
            'name',
          ),
          avatar: avatar,
          phone: BuiltValueNullFieldError.checkNotNull(
            phone,
            r'PartnerRequestApplicantDto',
            'phone',
          ),
          email: BuiltValueNullFieldError.checkNotNull(
            email,
            r'PartnerRequestApplicantDto',
            'email',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
