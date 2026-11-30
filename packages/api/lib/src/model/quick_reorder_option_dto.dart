//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'quick_reorder_option_dto.g.dart';

/// QuickReorderOptionDto
///
/// Properties:
/// * [id] 
/// * [name] 
/// * [nameAr] 
/// * [priceAdded] 
@BuiltValue()
abstract class QuickReorderOptionDto implements Built<QuickReorderOptionDto, QuickReorderOptionDtoBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'name')
  String get name;

  @BuiltValueField(wireName: r'nameAr')
  JsonObject? get nameAr;

  @BuiltValueField(wireName: r'priceAdded')
  num get priceAdded;

  QuickReorderOptionDto._();

  factory QuickReorderOptionDto([void updates(QuickReorderOptionDtoBuilder b)]) = _$QuickReorderOptionDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(QuickReorderOptionDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<QuickReorderOptionDto> get serializer => _$QuickReorderOptionDtoSerializer();
}

class _$QuickReorderOptionDtoSerializer implements PrimitiveSerializer<QuickReorderOptionDto> {
  @override
  final Iterable<Type> types = const [QuickReorderOptionDto, _$QuickReorderOptionDto];

  @override
  final String wireName = r'QuickReorderOptionDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    QuickReorderOptionDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(
      object.id,
      specifiedType: const FullType(String),
    );
    yield r'name';
    yield serializers.serialize(
      object.name,
      specifiedType: const FullType(String),
    );
    if (object.nameAr != null) {
      yield r'nameAr';
      yield serializers.serialize(
        object.nameAr,
        specifiedType: const FullType.nullable(JsonObject),
      );
    }
    yield r'priceAdded';
    yield serializers.serialize(
      object.priceAdded,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    QuickReorderOptionDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required QuickReorderOptionDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.id = valueDes;
          break;
        case r'name':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(String),
          ) as String;
          result.name = valueDes;
          break;
        case r'nameAr':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(JsonObject),
          ) as JsonObject?;
          if (valueDes == null) continue;
          result.nameAr = valueDes;
          break;
        case r'priceAdded':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.priceAdded = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  QuickReorderOptionDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = QuickReorderOptionDtoBuilder();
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

