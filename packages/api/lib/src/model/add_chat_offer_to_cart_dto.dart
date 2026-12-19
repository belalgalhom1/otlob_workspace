//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'add_chat_offer_to_cart_dto.g.dart';

/// AddChatOfferToCartDto
///
/// Properties:
/// * [offerMessageId] - Chat offer message ID (adds all items, variants, options, and quantities from the offer atomically)
@BuiltValue()
abstract class AddChatOfferToCartDto implements Built<AddChatOfferToCartDto, AddChatOfferToCartDtoBuilder> {
  /// Chat offer message ID (adds all items, variants, options, and quantities from the offer atomically)
  @BuiltValueField(wireName: r'offerMessageId')
  String get offerMessageId;

  AddChatOfferToCartDto._();

  factory AddChatOfferToCartDto([void updates(AddChatOfferToCartDtoBuilder b)]) = _$AddChatOfferToCartDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(AddChatOfferToCartDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<AddChatOfferToCartDto> get serializer => _$AddChatOfferToCartDtoSerializer();
}

class _$AddChatOfferToCartDtoSerializer implements PrimitiveSerializer<AddChatOfferToCartDto> {
  @override
  final Iterable<Type> types = const [AddChatOfferToCartDto, _$AddChatOfferToCartDto];

  @override
  final String wireName = r'AddChatOfferToCartDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    AddChatOfferToCartDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'offerMessageId';
    yield serializers.serialize(
      object.offerMessageId,
      specifiedType: const FullType(String),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    AddChatOfferToCartDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required AddChatOfferToCartDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'offerMessageId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.offerMessageId = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  AddChatOfferToCartDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = AddChatOfferToCartDtoBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}

