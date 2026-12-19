// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'partner_request_item_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PartnerRequestItemDto extends PartnerRequestItemDto {
  @override
  final String id;
  @override
  final String userId;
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
  final bool whatsappUpdates;
  @override
  final String? notes;
  @override
  final PartnerRequestStatus status;
  @override
  final String? adminNotes;
  @override
  final String? reviewedById;
  @override
  final DateTime? reviewedAt;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final PartnerRequestApplicantDto? applicant;
  @override
  final PartnerRequestReviewerDto? reviewer;

  factory _$PartnerRequestItemDto([
    void Function(PartnerRequestItemDtoBuilder)? updates,
  ]) => (PartnerRequestItemDtoBuilder()..update(updates))._build();

  _$PartnerRequestItemDto._({
    required this.id,
    required this.userId,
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
    required this.whatsappUpdates,
    this.notes,
    required this.status,
    this.adminNotes,
    this.reviewedById,
    this.reviewedAt,
    required this.createdAt,
    required this.updatedAt,
    this.applicant,
    this.reviewer,
  }) : super._();
  @override
  PartnerRequestItemDto rebuild(
    void Function(PartnerRequestItemDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  PartnerRequestItemDtoBuilder toBuilder() =>
      PartnerRequestItemDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PartnerRequestItemDto &&
        id == other.id &&
        userId == other.userId &&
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
        notes == other.notes &&
        status == other.status &&
        adminNotes == other.adminNotes &&
        reviewedById == other.reviewedById &&
        reviewedAt == other.reviewedAt &&
        createdAt == other.createdAt &&
        updatedAt == other.updatedAt &&
        applicant == other.applicant &&
        reviewer == other.reviewer;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, userId.hashCode);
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
    _$hash = $jc(_$hash, status.hashCode);
    _$hash = $jc(_$hash, adminNotes.hashCode);
    _$hash = $jc(_$hash, reviewedById.hashCode);
    _$hash = $jc(_$hash, reviewedAt.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, updatedAt.hashCode);
    _$hash = $jc(_$hash, applicant.hashCode);
    _$hash = $jc(_$hash, reviewer.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PartnerRequestItemDto')
          ..add('id', id)
          ..add('userId', userId)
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
          ..add('notes', notes)
          ..add('status', status)
          ..add('adminNotes', adminNotes)
          ..add('reviewedById', reviewedById)
          ..add('reviewedAt', reviewedAt)
          ..add('createdAt', createdAt)
          ..add('updatedAt', updatedAt)
          ..add('applicant', applicant)
          ..add('reviewer', reviewer))
        .toString();
  }
}

class PartnerRequestItemDtoBuilder
    implements Builder<PartnerRequestItemDto, PartnerRequestItemDtoBuilder> {
  _$PartnerRequestItemDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _userId;
  String? get userId => _$this._userId;
  set userId(String? userId) => _$this._userId = userId;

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

  PartnerRequestStatus? _status;
  PartnerRequestStatus? get status => _$this._status;
  set status(PartnerRequestStatus? status) => _$this._status = status;

  String? _adminNotes;
  String? get adminNotes => _$this._adminNotes;
  set adminNotes(String? adminNotes) => _$this._adminNotes = adminNotes;

  String? _reviewedById;
  String? get reviewedById => _$this._reviewedById;
  set reviewedById(String? reviewedById) => _$this._reviewedById = reviewedById;

  DateTime? _reviewedAt;
  DateTime? get reviewedAt => _$this._reviewedAt;
  set reviewedAt(DateTime? reviewedAt) => _$this._reviewedAt = reviewedAt;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  DateTime? _updatedAt;
  DateTime? get updatedAt => _$this._updatedAt;
  set updatedAt(DateTime? updatedAt) => _$this._updatedAt = updatedAt;

  PartnerRequestApplicantDtoBuilder? _applicant;
  PartnerRequestApplicantDtoBuilder get applicant =>
      _$this._applicant ??= PartnerRequestApplicantDtoBuilder();
  set applicant(PartnerRequestApplicantDtoBuilder? applicant) =>
      _$this._applicant = applicant;

  PartnerRequestReviewerDtoBuilder? _reviewer;
  PartnerRequestReviewerDtoBuilder get reviewer =>
      _$this._reviewer ??= PartnerRequestReviewerDtoBuilder();
  set reviewer(PartnerRequestReviewerDtoBuilder? reviewer) =>
      _$this._reviewer = reviewer;

  PartnerRequestItemDtoBuilder() {
    PartnerRequestItemDto._defaults(this);
  }

  PartnerRequestItemDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _userId = $v.userId;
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
      _status = $v.status;
      _adminNotes = $v.adminNotes;
      _reviewedById = $v.reviewedById;
      _reviewedAt = $v.reviewedAt;
      _createdAt = $v.createdAt;
      _updatedAt = $v.updatedAt;
      _applicant = $v.applicant?.toBuilder();
      _reviewer = $v.reviewer?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PartnerRequestItemDto other) {
    _$v = other as _$PartnerRequestItemDto;
  }

  @override
  void update(void Function(PartnerRequestItemDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PartnerRequestItemDto build() => _build();

  _$PartnerRequestItemDto _build() {
    _$PartnerRequestItemDto _$result;
    try {
      _$result =
          _$v ??
          _$PartnerRequestItemDto._(
            id: BuiltValueNullFieldError.checkNotNull(
              id,
              r'PartnerRequestItemDto',
              'id',
            ),
            userId: BuiltValueNullFieldError.checkNotNull(
              userId,
              r'PartnerRequestItemDto',
              'userId',
            ),
            businessName: BuiltValueNullFieldError.checkNotNull(
              businessName,
              r'PartnerRequestItemDto',
              'businessName',
            ),
            firstName: BuiltValueNullFieldError.checkNotNull(
              firstName,
              r'PartnerRequestItemDto',
              'firstName',
            ),
            lastName: BuiltValueNullFieldError.checkNotNull(
              lastName,
              r'PartnerRequestItemDto',
              'lastName',
            ),
            businessType: BuiltValueNullFieldError.checkNotNull(
              businessType,
              r'PartnerRequestItemDto',
              'businessType',
            ),
            verticalId: verticalId,
            branchesCount: BuiltValueNullFieldError.checkNotNull(
              branchesCount,
              r'PartnerRequestItemDto',
              'branchesCount',
            ),
            roleInBusiness: BuiltValueNullFieldError.checkNotNull(
              roleInBusiness,
              r'PartnerRequestItemDto',
              'roleInBusiness',
            ),
            hasTradeLicense: BuiltValueNullFieldError.checkNotNull(
              hasTradeLicense,
              r'PartnerRequestItemDto',
              'hasTradeLicense',
            ),
            email: BuiltValueNullFieldError.checkNotNull(
              email,
              r'PartnerRequestItemDto',
              'email',
            ),
            mobileNumber: BuiltValueNullFieldError.checkNotNull(
              mobileNumber,
              r'PartnerRequestItemDto',
              'mobileNumber',
            ),
            storeLandline: storeLandline,
            whatsappUpdates: BuiltValueNullFieldError.checkNotNull(
              whatsappUpdates,
              r'PartnerRequestItemDto',
              'whatsappUpdates',
            ),
            notes: notes,
            status: BuiltValueNullFieldError.checkNotNull(
              status,
              r'PartnerRequestItemDto',
              'status',
            ),
            adminNotes: adminNotes,
            reviewedById: reviewedById,
            reviewedAt: reviewedAt,
            createdAt: BuiltValueNullFieldError.checkNotNull(
              createdAt,
              r'PartnerRequestItemDto',
              'createdAt',
            ),
            updatedAt: BuiltValueNullFieldError.checkNotNull(
              updatedAt,
              r'PartnerRequestItemDto',
              'updatedAt',
            ),
            applicant: _applicant?.build(),
            reviewer: _reviewer?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'applicant';
        _applicant?.build();
        _$failedField = 'reviewer';
        _reviewer?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'PartnerRequestItemDto',
          _$failedField,
          e.toString(),
        );
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
