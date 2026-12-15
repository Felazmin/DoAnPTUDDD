part of 'online_api.dart';

/// Engagement responses stay transient; public reviews may omit bookingId.
extension EngagementApi on OnlineApi {
  Future<Map<String, dynamic>> engagementList(
    String resource, {
    int page = 1,
    String search = '',
    Map<String, String> filters = const {},
  }) async => Map<String, dynamic>.from(
    await _request(
      'GET',
      'api/engagement/$resource?${Uri(queryParameters: {'page': '$page', if (search.isNotEmpty) 'search': search, ...filters}).query}',
    ) as Map,
  );
  Future<Map<String, dynamic>> engagementTicket(String id) async =>
      Map<String, dynamic>.from(
        await _request(
          'GET',
          'api/engagement/tickets/${Uri.encodeComponent(id)}',
        ) as Map,
      );
  Future<Map<String, dynamic>> engagementWrite(
    String method,
    String resource,
    Map<String, Object?> payload,
  ) async => Map<String, dynamic>.from(
    await _request(method, 'api/engagement/$resource', payload) as Map,
  );
}
