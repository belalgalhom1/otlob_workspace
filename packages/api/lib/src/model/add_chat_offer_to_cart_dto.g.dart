// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'add_chat_offer_to_cart_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AddChatOfferToCartDto extends AddChatOfferToCartDto {
  @override
  final String offerMessageId;

  factory _$AddChatOfferToCartDto([
    void Function(AddChatOfferToCartDtoBuilder)? updates,
  ]) => (AddChatOfferToCartDtoBuilder()..update(updates))._build();

  _$AddChatOfferToCartDto._({required this.offerMessageId}) : super._();
  @override
  AddChatOfferToCartDto rebuild(
    void Function(AddChatOfferToCartDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  AddChatOfferToCartDtoBuilder toBuilder() =>
      AddChatOfferToCartDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AddChatOfferToCartDto &&
        offerMessageId == other.offerMessageId;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, offerMessageId.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(
      r'AddChatOfferToCartDto',
    )..add('offerMessageId', offerMessageId)).toString();
  }
}

class AddChatOfferToCartDtoBuilder
    implements Builder<AddChatOfferToCartDto, AddChatOfferToCartDtoBuilder> {
  _$AddChatOfferToCartDto? _$v;

  String? _offerMessageId;
  String? get offerMessageId => _$this._offerMessageId;
  set offerMessageId(String? offerMessageId) =>
      _$this._offerMessageId = offerMessageId;

  AddChatOfferToCartDtoBuilder() {
    AddChatOfferToCartDto._defaults(this);
  }

  AddChatOfferToCartDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _offerMessageId = $v.offerMessageId;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AddChatOfferToCartDto other) {
    _$v = other as _$AddChatOfferToCartDto;
  }

  @override
  void update(void Function(AddChatOfferToCartDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AddChatOfferToCartDto build() => _build();

  _$AddChatOfferToCartDto _build() {
    final _$result =
        _$v ??
        _$AddChatOfferToCartDto._(
          offerMessageId: BuiltValueNullFieldError.checkNotNull(
            offerMessageId,
            r'AddChatOfferToCartDto',
            'offerMessageId',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
