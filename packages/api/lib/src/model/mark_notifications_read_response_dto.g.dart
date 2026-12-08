// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mark_notifications_read_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MarkNotificationsReadResponseDto
    extends MarkNotificationsReadResponseDto {
  @override
  final num marked;

  factory _$MarkNotificationsReadResponseDto([
    void Function(MarkNotificationsReadResponseDtoBuilder)? updates,
  ]) => (MarkNotificationsReadResponseDtoBuilder()..update(updates))._build();

  _$MarkNotificationsReadResponseDto._({required this.marked}) : super._();
  @override
  MarkNotificationsReadResponseDto rebuild(
    void Function(MarkNotificationsReadResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  MarkNotificationsReadResponseDtoBuilder toBuilder() =>
      MarkNotificationsReadResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MarkNotificationsReadResponseDto && marked == other.marked;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, marked.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'MarkNotificationsReadResponseDto',
    )..add('marked', marked)).toString();
  }
}

class MarkNotificationsReadResponseDtoBuilder
    implements
        Builder<
          MarkNotificationsReadResponseDto,
          MarkNotificationsReadResponseDtoBuilder
        > {
  _$MarkNotificationsReadResponseDto? _$v;

  num? _marked;
  num? get marked => _$this._marked;
  set marked(num? marked) => _$this._marked = marked;

  MarkNotificationsReadResponseDtoBuilder() {
    MarkNotificationsReadResponseDto._defaults(this);
  }

  MarkNotificationsReadResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _marked = $v.marked;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MarkNotificationsReadResponseDto other) {
    _$v = other as _$MarkNotificationsReadResponseDto;
  }

  @override
  void update(void Function(MarkNotificationsReadResponseDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MarkNotificationsReadResponseDto build() => _build();

  _$MarkNotificationsReadResponseDto _build() {
    final _$result =
        _$v ??
        _$MarkNotificationsReadResponseDto._(
          marked: BuiltValueNullFieldError.checkNotNull(
            marked,
            r'MarkNotificationsReadResponseDto',
            'marked',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
