// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quick_reorder_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$QuickReorderResponseDto extends QuickReorderResponseDto {
  @override
  final BuiltList<QuickReorderItemDto> items;

  factory _$QuickReorderResponseDto([
    void Function(QuickReorderResponseDtoBuilder)? updates,
  ]) => (QuickReorderResponseDtoBuilder()..update(updates))._build();

  _$QuickReorderResponseDto._({required this.items}) : super._();
  @override
  QuickReorderResponseDto rebuild(
    void Function(QuickReorderResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  QuickReorderResponseDtoBuilder toBuilder() =>
      QuickReorderResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is QuickReorderResponseDto && items == other.items;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, items.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'QuickReorderResponseDto',
    )..add('items', items)).toString();
  }
}

class QuickReorderResponseDtoBuilder
    implements
        Builder<QuickReorderResponseDto, QuickReorderResponseDtoBuilder> {
  _$QuickReorderResponseDto? _$v;

  ListBuilder<QuickReorderItemDto>? _items;
  ListBuilder<QuickReorderItemDto> get items =>
      _$this._items ??= ListBuilder<QuickReorderItemDto>();
  set items(ListBuilder<QuickReorderItemDto>? items) => _$this._items = items;

  QuickReorderResponseDtoBuilder() {
    QuickReorderResponseDto._defaults(this);
  }

  QuickReorderResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _items = $v.items.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(QuickReorderResponseDto other) {
    _$v = other as _$QuickReorderResponseDto;
  }

  @override
  void update(void Function(QuickReorderResponseDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  QuickReorderResponseDto build() => _build();

  _$QuickReorderResponseDto _build() {
    _$QuickReorderResponseDto _$result;
    try {
      _$result = _$v ?? _$QuickReorderResponseDto._(items: items.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'items';
        items.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'QuickReorderResponseDto',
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
