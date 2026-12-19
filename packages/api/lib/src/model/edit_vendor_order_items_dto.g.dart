// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'edit_vendor_order_items_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$EditVendorOrderItemsDto extends EditVendorOrderItemsDto {
  @override
  final BuiltList<UpdateOrderItemQuantityDto>? updateItems;
  @override
  final BuiltList<String>? removeItemIds;
  @override
  final BuiltList<ReplaceVendorOrderItemDto>? replaceItems;
  @override
  final BuiltList<AddVendorOrderItemDto>? addItems;
  @override
  final String? note;
  @override
  final bool? notifyInChat;

  factory _$EditVendorOrderItemsDto([
    void Function(EditVendorOrderItemsDtoBuilder)? updates,
  ]) => (EditVendorOrderItemsDtoBuilder()..update(updates))._build();

  _$EditVendorOrderItemsDto._({
    this.updateItems,
    this.removeItemIds,
    this.replaceItems,
    this.addItems,
    this.note,
    this.notifyInChat,
  }) : super._();
  @override
  EditVendorOrderItemsDto rebuild(
    void Function(EditVendorOrderItemsDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  EditVendorOrderItemsDtoBuilder toBuilder() =>
      EditVendorOrderItemsDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is EditVendorOrderItemsDto &&
        updateItems == other.updateItems &&
        removeItemIds == other.removeItemIds &&
        replaceItems == other.replaceItems &&
        addItems == other.addItems &&
        note == other.note &&
        notifyInChat == other.notifyInChat;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, updateItems.hashCode);
    _$hash = $jc(_$hash, removeItemIds.hashCode);
    _$hash = $jc(_$hash, replaceItems.hashCode);
    _$hash = $jc(_$hash, addItems.hashCode);
    _$hash = $jc(_$hash, note.hashCode);
    _$hash = $jc(_$hash, notifyInChat.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'EditVendorOrderItemsDto')
          ..add('updateItems', updateItems)
          ..add('removeItemIds', removeItemIds)
          ..add('replaceItems', replaceItems)
          ..add('addItems', addItems)
          ..add('note', note)
          ..add('notifyInChat', notifyInChat))
        .toString();
  }
}

class EditVendorOrderItemsDtoBuilder
    implements
        Builder<EditVendorOrderItemsDto, EditVendorOrderItemsDtoBuilder> {
  _$EditVendorOrderItemsDto? _$v;

  ListBuilder<UpdateOrderItemQuantityDto>? _updateItems;
  ListBuilder<UpdateOrderItemQuantityDto> get updateItems =>
      _$this._updateItems ??= ListBuilder<UpdateOrderItemQuantityDto>();
  set updateItems(ListBuilder<UpdateOrderItemQuantityDto>? updateItems) =>
      _$this._updateItems = updateItems;

  ListBuilder<String>? _removeItemIds;
  ListBuilder<String> get removeItemIds =>
      _$this._removeItemIds ??= ListBuilder<String>();
  set removeItemIds(ListBuilder<String>? removeItemIds) =>
      _$this._removeItemIds = removeItemIds;

  ListBuilder<ReplaceVendorOrderItemDto>? _replaceItems;
  ListBuilder<ReplaceVendorOrderItemDto> get replaceItems =>
      _$this._replaceItems ??= ListBuilder<ReplaceVendorOrderItemDto>();
  set replaceItems(ListBuilder<ReplaceVendorOrderItemDto>? replaceItems) =>
      _$this._replaceItems = replaceItems;

  ListBuilder<AddVendorOrderItemDto>? _addItems;
  ListBuilder<AddVendorOrderItemDto> get addItems =>
      _$this._addItems ??= ListBuilder<AddVendorOrderItemDto>();
  set addItems(ListBuilder<AddVendorOrderItemDto>? addItems) =>
      _$this._addItems = addItems;

  String? _note;
  String? get note => _$this._note;
  set note(String? note) => _$this._note = note;

  bool? _notifyInChat;
  bool? get notifyInChat => _$this._notifyInChat;
  set notifyInChat(bool? notifyInChat) => _$this._notifyInChat = notifyInChat;

  EditVendorOrderItemsDtoBuilder() {
    EditVendorOrderItemsDto._defaults(this);
  }

  EditVendorOrderItemsDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _updateItems = $v.updateItems?.toBuilder();
      _removeItemIds = $v.removeItemIds?.toBuilder();
      _replaceItems = $v.replaceItems?.toBuilder();
      _addItems = $v.addItems?.toBuilder();
      _note = $v.note;
      _notifyInChat = $v.notifyInChat;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(EditVendorOrderItemsDto other) {
    _$v = other as _$EditVendorOrderItemsDto;
  }

  @override
  void update(void Function(EditVendorOrderItemsDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  EditVendorOrderItemsDto build() => _build();

  _$EditVendorOrderItemsDto _build() {
    _$EditVendorOrderItemsDto _$result;
    try {
      _$result =
          _$v ??
          _$EditVendorOrderItemsDto._(
            updateItems: _updateItems?.build(),
            removeItemIds: _removeItemIds?.build(),
            replaceItems: _replaceItems?.build(),
            addItems: _addItems?.build(),
            note: note,
            notifyInChat: notifyInChat,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'updateItems';
        _updateItems?.build();
        _$failedField = 'removeItemIds';
        _removeItemIds?.build();
        _$failedField = 'replaceItems';
        _replaceItems?.build();
        _$failedField = 'addItems';
        _addItems?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(
          r'EditVendorOrderItemsDto',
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
