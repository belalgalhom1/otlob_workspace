// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quick_reorder_option_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$QuickReorderOptionDto extends QuickReorderOptionDto {
  @override
  final String id;
  @override
  final String name;
  @override
  final JsonObject? nameAr;
  @override
  final num priceAdded;

  factory _$QuickReorderOptionDto([
    void Function(QuickReorderOptionDtoBuilder)? updates,
  ]) => (QuickReorderOptionDtoBuilder()..update(updates))._build();

  _$QuickReorderOptionDto._({
    required this.id,
    required this.name,
    this.nameAr,
    required this.priceAdded,
  }) : super._();
  @override
  QuickReorderOptionDto rebuild(
    void Function(QuickReorderOptionDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  QuickReorderOptionDtoBuilder toBuilder() =>
      QuickReorderOptionDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is QuickReorderOptionDto &&
        id == other.id &&
        name == other.name &&
        nameAr == other.nameAr &&
        priceAdded == other.priceAdded;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, nameAr.hashCode);
    _$hash = $jc(_$hash, priceAdded.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'QuickReorderOptionDto')
          ..add('id', id)
          ..add('name', name)
          ..add('nameAr', nameAr)
          ..add('priceAdded', priceAdded))
        .toString();
  }
}

class QuickReorderOptionDtoBuilder
    implements Builder<QuickReorderOptionDto, QuickReorderOptionDtoBuilder> {
  _$QuickReorderOptionDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  JsonObject? _nameAr;
  JsonObject? get nameAr => _$this._nameAr;
  set nameAr(JsonObject? nameAr) => _$this._nameAr = nameAr;

  num? _priceAdded;
  num? get priceAdded => _$this._priceAdded;
  set priceAdded(num? priceAdded) => _$this._priceAdded = priceAdded;

  QuickReorderOptionDtoBuilder() {
    QuickReorderOptionDto._defaults(this);
  }

  QuickReorderOptionDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _name = $v.name;
      _nameAr = $v.nameAr;
      _priceAdded = $v.priceAdded;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(QuickReorderOptionDto other) {
    _$v = other as _$QuickReorderOptionDto;
  }

  @override
  void update(void Function(QuickReorderOptionDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  QuickReorderOptionDto build() => _build();

  _$QuickReorderOptionDto _build() {
    final _$result =
        _$v ??
        _$QuickReorderOptionDto._(
          id: BuiltValueNullFieldError.checkNotNull(
            id,
            r'QuickReorderOptionDto',
            'id',
          ),
          name: BuiltValueNullFieldError.checkNotNull(
            name,
            r'QuickReorderOptionDto',
            'name',
          ),
          nameAr: nameAr,
          priceAdded: BuiltValueNullFieldError.checkNotNull(
            priceAdded,
            r'QuickReorderOptionDto',
            'priceAdded',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
