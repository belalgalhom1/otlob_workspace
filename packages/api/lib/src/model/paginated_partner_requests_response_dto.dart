//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:api/src/model/partner_request_item_dto.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'paginated_partner_requests_response_dto.g.dart';

/// PaginatedPartnerRequestsResponseDto
///
/// Properties:
/// * [items] 
/// * [total] 
/// * [pendingCount] 
/// * [page] 
/// * [limit] 
/// * [totalPages] 
@BuiltValue()
abstract class PaginatedPartnerRequestsResponseDto implements Built<PaginatedPartnerRequestsResponseDto, PaginatedPartnerRequestsResponseDtoBuilder> {
  @BuiltValueField(wireName: r'items')
  BuiltList<PartnerRequestItemDto> get items;

  @BuiltValueField(wireName: r'total')
  num get total;

  @BuiltValueField(wireName: r'pendingCount')
  num get pendingCount;

  @BuiltValueField(wireName: r'page')
  num get page;

  @BuiltValueField(wireName: r'limit')
  num get limit;

  @BuiltValueField(wireName: r'totalPages')
  num get totalPages;

  PaginatedPartnerRequestsResponseDto._();

  factory PaginatedPartnerRequestsResponseDto([void updates(PaginatedPartnerRequestsResponseDtoBuilder b)]) = _$PaginatedPartnerRequestsResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaginatedPartnerRequestsResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaginatedPartnerRequestsResponseDto> get serializer => _$PaginatedPartnerRequestsResponseDtoSerializer();
}

class _$PaginatedPartnerRequestsResponseDtoSerializer implements PrimitiveSerializer<PaginatedPartnerRequestsResponseDto> {
  @override
  final Iterable<Type> types = const [PaginatedPartnerRequestsResponseDto, _$PaginatedPartnerRequestsResponseDto];

  @override
  final String wireName = r'PaginatedPartnerRequestsResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaginatedPartnerRequestsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'items';
    yield serializers.serialize(
      object.items,
      specifiedType: const FullType(BuiltList, [FullType(PartnerRequestItemDto)]),
    );
    yield r'total';
    yield serializers.serialize(
      object.total,
      specifiedType: const FullType(num),
    );
    yield r'pendingCount';
    yield serializers.serialize(
      object.pendingCount,
      specifiedType: const FullType(num),
    );
    yield r'page';
    yield serializers.serialize(
      object.page,
      specifiedType: const FullType(num),
    );
    yield r'limit';
    yield serializers.serialize(
      object.limit,
      specifiedType: const FullType(num),
    );
    yield r'totalPages';
    yield serializers.serialize(
      object.totalPages,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    PaginatedPartnerRequestsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaginatedPartnerRequestsResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'items':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(PartnerRequestItemDto)]),
          ) as BuiltList<PartnerRequestItemDto>;
          result.items.replace(valueDes);
          break;
        case r'total':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.total = valueDes;
          break;
        case r'pendingCount':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.pendingCount = valueDes;
          break;
        case r'page':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.page = valueDes;
          break;
        case r'limit':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.limit = valueDes;
          break;
        case r'totalPages':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.totalPages = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaginatedPartnerRequestsResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaginatedPartnerRequestsResponseDtoBuilder();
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

