// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'delete_notification_response_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$DeleteNotificationResponseDto extends DeleteNotificationResponseDto {
  @override
  final bool deleted;

  factory _$DeleteNotificationResponseDto([
    void Function(DeleteNotificationResponseDtoBuilder)? updates,
  ]) => (DeleteNotificationResponseDtoBuilder()..update(updates))._build();

  _$DeleteNotificationResponseDto._({required this.deleted}) : super._();
  @override
  DeleteNotificationResponseDto rebuild(
    void Function(DeleteNotificationResponseDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  DeleteNotificationResponseDtoBuilder toBuilder() =>
      DeleteNotificationResponseDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is DeleteNotificationResponseDto && deleted == other.deleted;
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
      r'DeleteNotificationResponseDto',
    )..add('deleted', deleted)).toString();
  }
}

class DeleteNotificationResponseDtoBuilder
    implements
        Builder<
          DeleteNotificationResponseDto,
          DeleteNotificationResponseDtoBuilder
        > {
  _$DeleteNotificationResponseDto? _$v;

  bool? _deleted;
  bool? get deleted => _$this._deleted;
  set deleted(bool? deleted) => _$this._deleted = deleted;

  DeleteNotificationResponseDtoBuilder() {
    DeleteNotificationResponseDto._defaults(this);
  }

  DeleteNotificationResponseDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _deleted = $v.deleted;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(DeleteNotificationResponseDto other) {
    _$v = other as _$DeleteNotificationResponseDto;
  }

  @override
  void update(void Function(DeleteNotificationResponseDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  DeleteNotificationResponseDto build() => _build();

  _$DeleteNotificationResponseDto _build() {
    final _$result =
        _$v ??
        _$DeleteNotificationResponseDto._(
          deleted: BuiltValueNullFieldError.checkNotNull(
            deleted,
            r'DeleteNotificationResponseDto',
            'deleted',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
