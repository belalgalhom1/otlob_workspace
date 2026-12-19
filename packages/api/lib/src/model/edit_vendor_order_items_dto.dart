//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/update_order_item_quantity_dto.dart';
import 'package:api/src/model/add_vendor_order_item_dto.dart';
import 'package:built_collection/built_collection.dart';
import 'package:api/src/model/replace_vendor_order_item_dto.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'edit_vendor_order_items_dto.g.dart';

/// EditVendorOrderItemsDto
///
/// Properties:
/// * [updateItems] - Existing items whose quantities should be updated
/// * [removeItemIds] - Existing OrderItem IDs to mark unavailable/remove
/// * [replaceItems] - Existing items to replace with substitute items
/// * [addItems] - New items to add to this vendor portion
/// * [note] - Optional message/note explaining the modification to the customer
/// * [notifyInChat] - Whether to post an automatic change summary in the order chat
@BuiltValue()
abstract class EditVendorOrderItemsDto implements Built<EditVendorOrderItemsDto, EditVendorOrderItemsDtoBuilder> {
  /// Existing items whose quantities should be updated
  @BuiltValueField(wireName: r'updateItems')
  BuiltList<UpdateOrderItemQuantityDto>? get updateItems;

  /// Existing OrderItem IDs to mark unavailable/remove
  @BuiltValueField(wireName: r'removeItemIds')
  BuiltList<String>? get removeItemIds;

  /// Existing items to replace with substitute items
  @BuiltValueField(wireName: r'replaceItems')
  BuiltList<ReplaceVendorOrderItemDto>? get replaceItems;

  /// New items to add to this vendor portion
  @BuiltValueField(wireName: r'addItems')
  BuiltList<AddVendorOrderItemDto>? get addItems;

  /// Optional message/note explaining the modification to the customer
  @BuiltValueField(wireName: r'note')
  String? get note;

  /// Whether to post an automatic change summary in the order chat
  @BuiltValueField(wireName: r'notifyInChat')
  bool? get notifyInChat;

  EditVendorOrderItemsDto._();

  factory EditVendorOrderItemsDto([void updates(EditVendorOrderItemsDtoBuilder b)]) = _$EditVendorOrderItemsDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(EditVendorOrderItemsDtoBuilder b) => b
      ..notifyInChat = true;

  @BuiltValueSerializer(custom: true)
  static Serializer<EditVendorOrderItemsDto> get serializer => _$EditVendorOrderItemsDtoSerializer();
}

class _$EditVendorOrderItemsDtoSerializer implements PrimitiveSerializer<EditVendorOrderItemsDto> {
  @override
  final Iterable<Type> types = const [EditVendorOrderItemsDto, _$EditVendorOrderItemsDto];

  @override
  final String wireName = r'EditVendorOrderItemsDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    EditVendorOrderItemsDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.updateItems != null) {
      yield r'updateItems';
      yield serializers.serialize(
        object.updateItems,
        specifiedType: const FullType(BuiltList, [FullType(UpdateOrderItemQuantityDto)]),
      );
    }
    if (object.removeItemIds != null) {
      yield r'removeItemIds';
      yield serializers.serialize(
        object.removeItemIds,
        specifiedType: const FullType(BuiltList, [FullType(String)]),
      );
    }
    if (object.replaceItems != null) {
      yield r'replaceItems';
      yield serializers.serialize(
        object.replaceItems,
        specifiedType: const FullType(BuiltList, [FullType(ReplaceVendorOrderItemDto)]),
      );
    }
    if (object.addItems != null) {
      yield r'addItems';
      yield serializers.serialize(
        object.addItems,
        specifiedType: const FullType(BuiltList, [FullType(AddVendorOrderItemDto)]),
      );
    }
    if (object.note != null) {
      yield r'note';
      yield serializers.serialize(
        object.note,
        specifiedType: const FullType(String),
      );
    }
    if (object.notifyInChat != null) {
      yield r'notifyInChat';
      yield serializers.serialize(
        object.notifyInChat,
        specifiedType: const FullType(bool),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    EditVendorOrderItemsDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required EditVendorOrderItemsDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'updateItems':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(UpdateOrderItemQuantityDto)]),
          ) as BuiltList<UpdateOrderItemQuantityDto>;
          result.updateItems.replace(valueDes);
          break;
        case r'removeItemIds':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.removeItemIds.replace(valueDes);
          break;
        case r'replaceItems':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(ReplaceVendorOrderItemDto)]),
          ) as BuiltList<ReplaceVendorOrderItemDto>;
          result.replaceItems.replace(valueDes);
          break;
        case r'addItems':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(AddVendorOrderItemDto)]),
          ) as BuiltList<AddVendorOrderItemDto>;
          result.addItems.replace(valueDes);
          break;
        case r'note':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.note = valueDes;
          break;
        case r'notifyInChat':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.notifyInChat = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  EditVendorOrderItemsDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = EditVendorOrderItemsDtoBuilder();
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

