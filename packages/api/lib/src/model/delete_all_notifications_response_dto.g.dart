// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'delete_all_notifications_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$DeleteAllNotificationsResponseDto
    extends DeleteAllNotificationsResponseDto {
  @override
  final num deleted;

  factory _$DeleteAllNotificationsResponseDto([
    void Function(DeleteAllNotificationsResponseDtoBuilder)? updates,
  ]) => (DeleteAllNotificationsResponseDtoBuilder()..update(updates))._build();

  _$DeleteAllNotificationsResponseDto._({required this.deleted}) : super._();
  @override
  DeleteAllNotificationsResponseDto rebuild(
    void Function(DeleteAllNotificationsResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  DeleteAllNotificationsResponseDtoBuilder toBuilder() =>
      DeleteAllNotificationsResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is DeleteAllNotificationsResponseDto &&
        deleted == other.deleted;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, deleted.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'DeleteAllNotificationsResponseDto',
    )..add('deleted', deleted)).toString();
  }
}

class DeleteAllNotificationsResponseDtoBuilder
    implements
        Builder<
          DeleteAllNotificationsResponseDto,
          DeleteAllNotificationsResponseDtoBuilder
        > {
  _$DeleteAllNotificationsResponseDto? _$v;

  num? _deleted;
  num? get deleted => _$this._deleted;
  set deleted(num? deleted) => _$this._deleted = deleted;

  DeleteAllNotificationsResponseDtoBuilder() {
    DeleteAllNotificationsResponseDto._defaults(this);
  }

  DeleteAllNotificationsResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _deleted = $v.deleted;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(DeleteAllNotificationsResponseDto other) {
    _$v = other as _$DeleteAllNotificationsResponseDto;
  }

  @override
  void update(
    void Function(DeleteAllNotificationsResponseDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  DeleteAllNotificationsResponseDto build() => _build();

  _$DeleteAllNotificationsResponseDto _build() {
    final _$result =
        _$v ??
        _$DeleteAllNotificationsResponseDto._(
          deleted: BuiltValueNullFieldError.checkNotNull(
            deleted,
            r'DeleteAllNotificationsResponseDto',
            'deleted',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
