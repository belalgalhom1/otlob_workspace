//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'user_notification_settings_response_dto.g.dart';

/// UserNotificationSettingsResponseDto
///
/// Properties:
/// * [id] 
/// * [userId] 
/// * [pushEnabled] 
/// * [orderUpdates] 
/// * [chatMessages] 
/// * [promotions] 
/// * [system] 
/// * [ticketUpdates] 
/// * [paymentUpdates] 
/// * [updatedAt] 
@BuiltValue()
abstract class UserNotificationSettingsResponseDto implements Built<UserNotificationSettingsResponseDto, UserNotificationSettingsResponseDtoBuilder> {
  @BuiltValueField(wireName: r'id')
  String? get id;

  @BuiltValueField(wireName: r'userId')
  String? get userId;

  @BuiltValueField(wireName: r'pushEnabled')
  bool get pushEnabled;

  @BuiltValueField(wireName: r'orderUpdates')
  bool get orderUpdates;

  @BuiltValueField(wireName: r'chatMessages')
  bool get chatMessages;

  @BuiltValueField(wireName: r'promotions')
  bool get promotions;

  @BuiltValueField(wireName: r'system')
  bool get system;

  @BuiltValueField(wireName: r'ticketUpdates')
  bool get ticketUpdates;

  @BuiltValueField(wireName: r'paymentUpdates')
  bool get paymentUpdates;

  @BuiltValueField(wireName: r'updatedAt')
  DateTime? get updatedAt;

  UserNotificationSettingsResponseDto._();

  factory UserNotificationSettingsResponseDto([void updates(UserNotificationSettingsResponseDtoBuilder b)]) = _$UserNotificationSettingsResponseDto;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(UserNotificationSettingsResponseDtoBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<UserNotificationSettingsResponseDto> get serializer => _$UserNotificationSettingsResponseDtoSerializer();
}

class _$UserNotificationSettingsResponseDtoSerializer implements PrimitiveSerializer<UserNotificationSettingsResponseDto> {
  @override
  final Iterable<Type> types = const [UserNotificationSettingsResponseDto, _$UserNotificationSettingsResponseDto];

  @override
  final String wireName = r'UserNotificationSettingsResponseDto';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    UserNotificationSettingsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.id != null) {
      yield r'id';
      yield serializers.serialize(
        object.id,
        specifiedType: const FullType.nullable(String),
      );
    }
    if (object.userId != null) {
      yield r'userId';
      yield serializers.serialize(
        object.userId,
        specifiedType: const FullType.nullable(String),
      );
    }
    yield r'pushEnabled';
    yield serializers.serialize(
      object.pushEnabled,
      specifiedType: const FullType(bool),
    );
    yield r'orderUpdates';
    yield serializers.serialize(
      object.orderUpdates,
      specifiedType: const FullType(bool),
    );
    yield r'chatMessages';
    yield serializers.serialize(
      object.chatMessages,
      specifiedType: const FullType(bool),
    );
    yield r'promotions';
    yield serializers.serialize(
      object.promotions,
      specifiedType: const FullType(bool),
    );
    yield r'system';
    yield serializers.serialize(
      object.system,
      specifiedType: const FullType(bool),
    );
    yield r'ticketUpdates';
    yield serializers.serialize(
      object.ticketUpdates,
      specifiedType: const FullType(bool),
    );
    yield r'paymentUpdates';
    yield serializers.serialize(
      object.paymentUpdates,
      specifiedType: const FullType(bool),
    );
    if (object.updatedAt != null) {
      yield r'updatedAt';
      yield serializers.serialize(
        object.updatedAt,
        specifiedType: const FullType.nullable(DateTime),
      );
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    UserNotificationSettingsResponseDto object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required UserNotificationSettingsResponseDtoBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.id = valueDes;
          break;
        case r'userId':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(String),
          ) as String?;
          if (valueDes == null) continue;
          result.userId = valueDes;
          break;
        case r'pushEnabled':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.pushEnabled = valueDes;
          break;
        case r'orderUpdates':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.orderUpdates = valueDes;
          break;
        case r'chatMessages':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.chatMessages = valueDes;
          break;
        case r'promotions':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.promotions = valueDes;
          break;
        case r'system':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.system = valueDes;
          break;
        case r'ticketUpdates':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.ticketUpdates = valueDes;
          break;
        case r'paymentUpdates':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(bool),
          ) as bool;
          result.paymentUpdates = valueDes;
          break;
        case r'updatedAt':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(DateTime),
          ) as DateTime?;
          if (valueDes == null) continue;
          result.updatedAt = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  UserNotificationSettingsResponseDto deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = UserNotificationSettingsResponseDtoBuilder();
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

