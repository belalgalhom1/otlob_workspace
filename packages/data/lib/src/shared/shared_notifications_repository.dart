import 'package:api/api.dart';
import 'response_parser.dart';

class SharedNotificationsRepository {
  final NotificationsApi _api;
  SharedNotificationsRepository(this._api);

  Future<dynamic> dispatchAnnouncement(DispatchAnnouncementDto dto) async {
    final response = await _api.notificationsControllerDispatchAnnouncement(
      dispatchAnnouncementDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<PaginatedNotificationsResponseDto> listPage({
    int page = 1,
    int limit = 20,
    bool? unreadOnly,
    NotificationType? type,
  }) async {
    final response = await _api.notificationsControllerList(
      page: page,
      limit: limit,
      unreadOnly: unreadOnly,
      type: type?.name,
    );
    return ResponseParser.parseTyped(
      response,
      PaginatedNotificationsResponseDto.serializer,
    );
  }

  Future<dynamic> list({
    int? page,
    int? limit,
    bool? unreadOnly,
    NotificationType? type,
  }) async {
    final response = await _api.notificationsControllerList(
      page: page,
      limit: limit,
      unreadOnly: unreadOnly,
      type: type?.name,
    );
    return ResponseParser.parse(response);
  }

  Future<NotificationItemDto> getOne(String id) async {
    final response = await _api.notificationsControllerGetOne(id: id);
    return ResponseParser.parseTyped(
      response,
      NotificationItemDto.serializer,
    );
  }

  Future<MarkNotificationsReadResponseDto> markRead({List<String>? ids}) async {
    final response = await _api.notificationsControllerMarkRead(
      markNotificationsReadDto: MarkNotificationsReadDto((b) {
        if (ids != null && ids.isNotEmpty) {
          b.ids.replace(ids);
        }
      }),
    );
    return ResponseParser.parseTyped(
      response,
      MarkNotificationsReadResponseDto.serializer,
    );
  }

  Future<NotificationItemDto> markOneRead(String id) async {
    final response = await _api.notificationsControllerMarkOneRead(id: id);
    return ResponseParser.parseTyped(
      response,
      NotificationItemDto.serializer,
    );
  }

  Future<int> unreadCount() async {
    final response = await _api.notificationsControllerUnreadCount();
    final parsed = ResponseParser.parse(response);
    return (parsed as num?)?.toInt() ?? 0;
  }

  Future<DeleteNotificationResponseDto> deleteOne(String id) async {
    final response = await _api.notificationsControllerDeleteOne(id: id);
    return ResponseParser.parseTyped(
      response,
      DeleteNotificationResponseDto.serializer,
    );
  }

  Future<DeleteReadNotificationsResponseDto> deleteAllRead() async {
    final response = await _api.notificationsControllerDeleteAllRead();
    return ResponseParser.parseTyped(
      response,
      DeleteReadNotificationsResponseDto.serializer,
    );
  }

  Future<DeleteAllNotificationsResponseDto> deleteAll() async {
    final response = await _api.notificationsControllerDeleteAll();
    return ResponseParser.parseTyped(
      response,
      DeleteAllNotificationsResponseDto.serializer,
    );
  }
}
