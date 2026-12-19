// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_partner_request_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CreatePartnerRequestDto extends CreatePartnerRequestDto {
  @override
  final String businessName;
  @override
  final String firstName;
  @override
  final String lastName;
  @override
  final String businessType;
  @override
  final String? verticalId;
  @override
  final num branchesCount;
  @override
  final PartnerBusinessRole roleInBusiness;
  @override
  final bool hasTradeLicense;
  @override
  final String email;
  @override
  final String mobileNumber;
  @override
  final String? storeLandline;
  @override
  final bool? whatsappUpdates;
  @override
  final String? notes;

  factory _$CreatePartnerRequestDto([
    void Function(CreatePartnerRequestDtoBuilder)? updates,
  ]) => (CreatePartnerRequestDtoBuilder()..update(updates))._build();

  _$CreatePartnerRequestDto._({
    required this.businessName,
    required this.firstName,
    required this.lastName,
    required this.businessType,
    this.verticalId,
    required this.branchesCount,
    required this.roleInBusiness,
    required this.hasTradeLicense,
    required this.email,
    required this.mobileNumber,
    this.storeLandline,
    this.whatsappUpdates,
    this.notes,
  }) : super._();
  @override
  CreatePartnerRequestDto rebuild(
    void Function(CreatePartnerRequestDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  CreatePartnerRequestDtoBuilder toBuilder() =>
      CreatePartnerRequestDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CreatePartnerRequestDto &&
        businessName == other.businessName &&
        firstName == other.firstName &&
        lastName == other.lastName &&
        businessType == other.businessType &&
        verticalId == other.verticalId &&
        branchesCount == other.branchesCount &&
        roleInBusiness == other.roleInBusiness &&
        hasTradeLicense == other.hasTradeLicense &&
        email == other.email &&
        mobileNumber == other.mobileNumber &&
        storeLandline == other.storeLandline &&
        whatsappUpdates == other.whatsappUpdates &&
        notes == other.notes;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, businessName.hashCode);
    _$hash = $jc(_$hash, firstName.hashCode);
    _$hash = $jc(_$hash, lastName.hashCode);
    _$hash = $jc(_$hash, businessType.hashCode);
    _$hash = $jc(_$hash, verticalId.hashCode);
    _$hash = $jc(_$hash, branchesCount.hashCode);
    _$hash = $jc(_$hash, roleInBusiness.hashCode);
    _$hash = $jc(_$hash, hasTradeLicense.hashCode);
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, mobileNumber.hashCode);
    _$hash = $jc(_$hash, storeLandline.hashCode);
    _$hash = $jc(_$hash, whatsappUpdates.hashCode);
    _$hash = $jc(_$hash, notes.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CreatePartnerRequestDto')
          ..add('businessName', businessName)
          ..add('firstName', firstName)
          ..add('lastName', lastName)
          ..add('businessType', businessType)
          ..add('verticalId', verticalId)
          ..add('branchesCount', branchesCount)
          ..add('roleInBusiness', roleInBusiness)
          ..add('hasTradeLicense', hasTradeLicense)
          ..add('email', email)
          ..add('mobileNumber', mobileNumber)
          ..add('storeLandline', storeLandline)
          ..add('whatsappUpdates', whatsappUpdates)
          ..add('notes', notes))
        .toString();
  }
}

class CreatePartnerRequestDtoBuilder
    implements
        Builder<CreatePartnerRequestDto, CreatePartnerRequestDtoBuilder> {
  _$CreatePartnerRequestDto? _$v;

  String? _businessName;
  String? get businessName => _$this._businessName;
  set businessName(String? businessName) => _$this._businessName = businessName;

  String? _firstName;
  String? get firstName => _$this._firstName;
  set firstName(String? firstName) => _$this._firstName = firstName;

  String? _lastName;
  String? get lastName => _$this._lastName;
  set lastName(String? lastName) => _$this._lastName = lastName;

  String? _businessType;
  String? get businessType => _$this._businessType;
  set businessType(String? businessType) => _$this._businessType = businessType;

  String? _verticalId;
  String? get verticalId => _$this._verticalId;
  set verticalId(String? verticalId) => _$this._verticalId = verticalId;

  num? _branchesCount;
  num? get branchesCount => _$this._branchesCount;
  set branchesCount(num? branchesCount) =>
      _$this._branchesCount = branchesCount;

  PartnerBusinessRole? _roleInBusiness;
  PartnerBusinessRole? get roleInBusiness => _$this._roleInBusiness;
  set roleInBusiness(PartnerBusinessRole? roleInBusiness) =>
      _$this._roleInBusiness = roleInBusiness;

  bool? _hasTradeLicense;
  bool? get hasTradeLicense => _$this._hasTradeLicense;
  set hasTradeLicense(bool? hasTradeLicense) =>
      _$this._hasTradeLicense = hasTradeLicense;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _mobileNumber;
  String? get mobileNumber => _$this._mobileNumber;
  set mobileNumber(String? mobileNumber) => _$this._mobileNumber = mobileNumber;

  String? _storeLandline;
  String? get storeLandline => _$this._storeLandline;
  set storeLandline(String? storeLandline) =>
      _$this._storeLandline = storeLandline;

  bool? _whatsappUpdates;
  bool? get whatsappUpdates => _$this._whatsappUpdates;
  set whatsappUpdates(bool? whatsappUpdates) =>
      _$this._whatsappUpdates = whatsappUpdates;

  String? _notes;
  String? get notes => _$this._notes;
  set notes(String? notes) => _$this._notes = notes;

  CreatePartnerRequestDtoBuilder() {
    CreatePartnerRequestDto._defaults(this);
  }

  CreatePartnerRequestDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _businessName = $v.businessName;
      _firstName = $v.firstName;
      _lastName = $v.lastName;
      _businessType = $v.businessType;
      _verticalId = $v.verticalId;
      _branchesCount = $v.branchesCount;
      _roleInBusiness = $v.roleInBusiness;
      _hasTradeLicense = $v.hasTradeLicense;
      _email = $v.email;
      _mobileNumber = $v.mobileNumber;
      _storeLandline = $v.storeLandline;
      _whatsappUpdates = $v.whatsappUpdates;
      _notes = $v.notes;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CreatePartnerRequestDto other) {
    _$v = other as _$CreatePartnerRequestDto;
  }

  @override
  void update(void Function(CreatePartnerRequestDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CreatePartnerRequestDto build() => _build();

  _$CreatePartnerRequestDto _build() {
    final _$result =
        _$v ??
        _$CreatePartnerRequestDto._(
          businessName: BuiltValueNullFieldError.checkNotNull(
            businessName,
            r'CreatePartnerRequestDto',
            'businessName',
          ),
          firstName: BuiltValueNullFieldError.checkNotNull(
            firstName,
            r'CreatePartnerRequestDto',
            'firstName',
          ),
          lastName: BuiltValueNullFieldError.checkNotNull(
            lastName,
            r'CreatePartnerRequestDto',
            'lastName',
          ),
          businessType: BuiltValueNullFieldError.checkNotNull(
            businessType,
            r'CreatePartnerRequestDto',
            'businessType',
          ),
          verticalId: verticalId,
          branchesCount: BuiltValueNullFieldError.checkNotNull(
            branchesCount,
            r'CreatePartnerRequestDto',
            'branchesCount',
          ),
          roleInBusiness: BuiltValueNullFieldError.checkNotNull(
            roleInBusiness,
            r'CreatePartnerRequestDto',
            'roleInBusiness',
          ),
          hasTradeLicense: BuiltValueNullFieldError.checkNotNull(
            hasTradeLicense,
            r'CreatePartnerRequestDto',
            'hasTradeLicense',
          ),
          email: BuiltValueNullFieldError.checkNotNull(
            email,
            r'CreatePartnerRequestDto',
            'email',
          ),
          mobileNumber: BuiltValueNullFieldError.checkNotNull(
            mobileNumber,
            r'CreatePartnerRequestDto',
            'mobileNumber',
          ),
          storeLandline: storeLandline,
          whatsappUpdates: whatsappUpdates,
          notes: notes,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
