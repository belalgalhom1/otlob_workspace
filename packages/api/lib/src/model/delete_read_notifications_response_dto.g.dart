// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'delete_read_notifications_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$DeleteReadNotificationsResponseDto
    extends DeleteReadNotificationsResponseDto {
  @override
  final num deleted;

  factory _$DeleteReadNotificationsResponseDto([
    void Function(DeleteReadNotificationsResponseDtoBuilder)? updates,
  ]) => (DeleteReadNotificationsResponseDtoBuilder()..update(updates))._build();

  _$DeleteReadNotificationsResponseDto._({required this.deleted}) : super._();
  @override
  DeleteReadNotificationsResponseDto rebuild(
    void Function(DeleteReadNotificationsResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  DeleteReadNotificationsResponseDtoBuilder toBuilder() =>
      DeleteReadNotificationsResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is DeleteReadNotificationsResponseDto &&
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
      r'DeleteReadNotificationsResponseDto',
    )..add('deleted', deleted)).toString();
  }
}

class DeleteReadNotificationsResponseDtoBuilder
    implements
        Builder<
          DeleteReadNotificationsResponseDto,
          DeleteReadNotificationsResponseDtoBuilder
        > {
  _$DeleteReadNotificationsResponseDto? _$v;

  num? _deleted;
  num? get deleted => _$this._deleted;
  set deleted(num? deleted) => _$this._deleted = deleted;

  DeleteReadNotificationsResponseDtoBuilder() {
    DeleteReadNotificationsResponseDto._defaults(this);
  }

  DeleteReadNotificationsResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _deleted = $v.deleted;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(DeleteReadNotificationsResponseDto other) {
    _$v = other as _$DeleteReadNotificationsResponseDto;
  }

  @override
  void update(
    void Function(DeleteReadNotificationsResponseDtoBuilder)? updates,
  ) {
    if (updates != null) updates(this);
  }

  @override
  DeleteReadNotificationsResponseDto build() => _build();

  _$DeleteReadNotificationsResponseDto _build() {
    final _$result =
        _$v ??
        _$DeleteReadNotificationsResponseDto._(
          deleted: BuiltValueNullFieldError.checkNotNull(
            deleted,
            r'DeleteReadNotificationsResponseDto',
            'deleted',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
