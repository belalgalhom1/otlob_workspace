import 'package:api/api.dart';
import 'package:dio/dio.dart';
import '../shared/response_parser.dart';

class AdminOffersRepository {
  final OffersApi _api;
  final Dio? _dio;
  AdminOffersRepository(this._api, {Dio? dio}) : _dio = dio;

  Future<List<dynamic>> getOffers({String? vendorId}) async {
    final response = await _api.offersControllerFindAll(vendorId: vendorId);
    return ResponseParser.parseList(response);
  }

  Future<dynamic> offersFindAll({String? vendorId}) async {
    final response = await _api.offersControllerFindAll(vendorId: vendorId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> createOffer(dynamic dto) async {
    final response = await _api.offersControllerCreate(createOfferDto: dto);
    return ResponseParser.parse(response);
  }

  Future<dynamic> offersUpdate({required String id, required UpdateOfferDto updateOfferDto}) async {
    final response = await _api.offersControllerUpdate(id: id, updateOfferDto: updateOfferDto);
    return ResponseParser.parse(response);
  }

  /// Updates the target business type (VendorVertical) for an offer.
  /// Pass null to place the offer back on the Home screen.
  Future<dynamic> updateOfferVertical(String id, String? verticalId) async {
    final dio = _dio;
    if (dio == null) {
      throw StateError('Dio instance is required to clear offer verticalId.');
    }
    final response = await dio.patch(
      '/offers/admin/$id',
      data: {'verticalId': verticalId},
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> offersRemove({required String id}) async {
    final response = await _api.offersControllerRemove(id: id);
    return ResponseParser.parse(response);
  }
}