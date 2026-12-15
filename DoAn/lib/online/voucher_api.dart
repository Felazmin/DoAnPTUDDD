part of 'online_api.dart';

extension VoucherApi on OnlineApi {
  Future<Map<String, dynamic>> vouchers({
    bool manage = false,
    int page = 1,
    String search = '',
    String? venue,
  }) async => await _request(
    'GET',
    'api/vouchers${manage ? '/manage' : ''}?${Uri(queryParameters: {'page': '$page', if (search.isNotEmpty) 'search': search, 'venueId': ?venue}).query}',
  ) as Map<String, dynamic>;
  Future<Map<String, dynamic>> voucherQuote(Map<String, Object?> input) async =>
      await _request('POST', 'api/vouchers/quote', input)
          as Map<String, dynamic>;
  Future<void> saveVoucher(String? id, Map<String, Object?> input) async {
    await _request(
      id == null ? 'POST' : 'PUT',
      id == null ? 'api/vouchers' : 'api/vouchers/${Uri.encodeComponent(id)}',
      input,
    );
  }
}
