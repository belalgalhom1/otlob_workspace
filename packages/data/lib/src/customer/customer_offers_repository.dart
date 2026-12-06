import 'package:api/api.dart';
import '../shared/response_parser.dart';

class CustomerOffersRepository {
  final OffersApi _api;
  CustomerOffersRepository(this._api);

  Future<dynamic> getOffers({
    String? verticalId,
    String? verticalSlug,
    bool? showOnHome,
  }) async {
    final response = await _api.offersControllerFindAllActive(
      verticalId: verticalId,
      verticalSlug: verticalSlug,
      showOnHome: showOnHome,
    );
    return ResponseParser.parseList(response);
  }
}
