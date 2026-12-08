//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:api/src/model/notification_item_dto.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'paginated_notifications_response_dto.g.dart';

/// PaginatedNotificationsResponseDto
///
/// Properties:
/// * [notifications] 
/// * [total] 
/// * [page] 
/// * [limit] 
/// * [totalPages] 
/// * [unreadCount] 
@BuiltValue()
abstract class PaginatedNotificationsResponseDto implements Built<PaginatedNotificationsResponseDto, PaginatedNotificationsResponseDtoBuilder> {
  @BuiltValueField(wireName: r'notifications')
  BuiltList<NotificationItemDto> get notifications;

  @BuiltValueField(wireName: r'total')
  num get total;

  @BuiltValueField(wireName: r'page')
  num get page;

  @BuiltValueField(wireName: r'limit')
  num get limit;

  @BuiltValueField(wireName: r'totalPages')
  num get totalPages;

  @BuiltValueField(wireName: r'unreadCount')
  num get unreadCount;

  PaginatedNotificationsResponseDto._();

  factory PaginatedNotificationsResponseDto([void updates(PaginatedNotificationsResponseDtoBuilder b)]) = _$PaginatedNotificationsResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaginatedNotificationsResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaginatedNotificationsResponseDto> get serializer => _$PaginatedNotificationsResponseDtoSerializer();
}

class _$PaginatedNotificationsResponseDtoSerializer implements PrimitiveSerializer<PaginatedNotificationsResponseDto> {
  @override
  final Iterable<Type> types = const [PaginatedNotificationsResponseDto, _$PaginatedNotificationsResponseDto];

  @override
  final String wireName = r'PaginatedNotificationsResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaginatedNotificationsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'notifications';
    yield serializers.serialize(
      object.notifications,
      specifiedType: const FullType(BuiltList, [FullType(NotificationItemDto)]),
    );
    yield r'total';
    yield serializers.serialize(
      object.total,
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
    yield r'unreadCount';
    yield serializers.serialize(
      object.unreadCount,
      specifiedType: const FullType(num),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    PaginatedNotificationsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaginatedNotificationsResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'notifications':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(NotificationItemDto)]),
          ) as BuiltList<NotificationItemDto>;
          result.notifications.replace(valueDes);
          break;
        case r'total':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.total = valueDes;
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
        case r'unreadCount':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(num),
          ) as num;
          result.unreadCount = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaginatedNotificationsResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaginatedNotificationsResponseDtoBuilder();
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

