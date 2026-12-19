// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'partner_request_reviewer_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PartnerRequestReviewerDto extends PartnerRequestReviewerDto {
  @override
  final String id;
  @override
  final String? name;

  factory _$PartnerRequestReviewerDto([
    void Function(PartnerRequestReviewerDtoBuilder)? updates,
  ]) => (PartnerRequestReviewerDtoBuilder()..update(updates))._build();

  _$PartnerRequestReviewerDto._({required this.id, this.name}) : super._();
  @override
  PartnerRequestReviewerDto rebuild(
    void Function(PartnerRequestReviewerDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  PartnerRequestReviewerDtoBuilder toBuilder() =>
      PartnerRequestReviewerDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PartnerRequestReviewerDto &&
        id == other.id &&
        name == other.name;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PartnerRequestReviewerDto')
          ..add('id', id)
          ..add('name', name))
        .toString();
  }
}

class PartnerRequestReviewerDtoBuilder
    implements
        Builder<PartnerRequestReviewerDto, PartnerRequestReviewerDtoBuilder> {
  _$PartnerRequestReviewerDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  PartnerRequestReviewerDtoBuilder() {
    PartnerRequestReviewerDto._defaults(this);
  }

  PartnerRequestReviewerDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _name = $v.name;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PartnerRequestReviewerDto other) {
    _$v = other as _$PartnerRequestReviewerDto;
  }

  @override
  void update(void Function(PartnerRequestReviewerDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PartnerRequestReviewerDto build() => _build();

  _$PartnerRequestReviewerDto _build() {
    final _$result =
        _$v ??
        _$PartnerRequestReviewerDto._(
          id: BuiltValueNullFieldError.checkNotNull(
            id,
            r'PartnerRequestReviewerDto',
            'id',
          ),
          name: name,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
