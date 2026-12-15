part of 'online_api.dart';

extension RoleCompletionApi on OnlineApi {
  Future<Map<String, dynamic>> ownerCustomers({
    int page = 1,
    String search = '',
    String filter = 'all',
  }) async => Map<String, dynamic>.from(
    await _request(
      'GET',
      'api/owner/customers?${Uri(queryParameters: {'page': '$page', 'search': search, 'filter': filter}).query}',
    ) as Map,
  );
}
