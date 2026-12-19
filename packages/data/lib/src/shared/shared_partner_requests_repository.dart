import 'package:api/api.dart';

import 'response_parser.dart';

class SharedPartnerRequestsRepository {
  final PartnerRequestsApi _api;

  SharedPartnerRequestsRepository(this._api);

  Future<PartnerRequestItemDto> submitRequest(
    CreatePartnerRequestDto dto,
  ) async {
    final response = await _api.partnerRequestsControllerCreate(
      createPartnerRequestDto: dto,
    );
    return ResponseParser.parseTyped(
      response,
      PartnerRequestItemDto.serializer,
    );
  }

  Future<List<PartnerRequestItemDto>> getMyRequests() async {
    final response = await _api.partnerRequestsControllerListMine();
    final raw = ResponseParser.parseList(response);
    if (raw is! List) return const [];
    final items = <PartnerRequestItemDto>[];
    for (final entry in raw) {
      if (entry is PartnerRequestItemDto) {
        items.add(entry);
      } else if (entry != null) {
        final deserialized = standardSerializers.deserializeWith(
          PartnerRequestItemDto.serializer,
          entry,
        );
        if (deserialized != null) {
          items.add(deserialized);
        }
      }
    }
    return items;
  }

  Future<PaginatedPartnerRequestsResponseDto> listAllRequests({
    PartnerRequestStatus? status,
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _api.partnerRequestsControllerFindAll(
      status: status,
      page: page,
      limit: limit,
    );
    return ResponseParser.parseTyped(
      response,
      PaginatedPartnerRequestsResponseDto.serializer,
    );
  }

  Future<PartnerRequestItemDto> getRequestById(String id) async {
    final response = await _api.partnerRequestsControllerFindOne(id: id);
    return ResponseParser.parseTyped(
      response,
      PartnerRequestItemDto.serializer,
    );
  }

  Future<PartnerRequestItemDto> updateStatus(
    String id, {
    required PartnerRequestStatus status,
    String? adminNotes,
  }) async {
    final dto = UpdatePartnerRequestStatusDto((b) {
      b.status = status;
      final trimmed = adminNotes?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        b.adminNotes = trimmed;
      }
    });
    final response = await _api.partnerRequestsControllerUpdateStatus(
      id: id,
      updatePartnerRequestStatusDto: dto,
    );
    return ResponseParser.parseTyped(
      response,
      PartnerRequestItemDto.serializer,
    );
  }
}
