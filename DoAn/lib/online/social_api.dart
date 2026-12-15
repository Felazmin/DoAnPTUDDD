part of 'online_api.dart';

extension SocialApi on OnlineApi {
  Future<List<Map<String, dynamic>>> socialEvents(
    String? venue,
    DateTime day,
  ) async => (await _request(
    'GET',
    'api/social/events?from=${day.toIso8601String().split('T').first}&to=${day.toIso8601String().split('T').first}${venue == null ? '' : '&venue=${Uri.encodeComponent(venue)}'}',
  ) as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> socialEvent(String id) async =>
      await _request('GET', 'api/social/events/$id') as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialManageEvents(int page) async =>
      await _request('GET', 'api/social/manage/events?page=$page')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialSaveEvent(
    String? id,
    Map<String, Object?> body,
  ) async => await _request(
    id == null ? 'POST' : 'PUT',
    id == null ? 'api/social/events' : 'api/social/events/$id',
    body,
  ) as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialCancelEvent(
    String id,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/social/events/$id/cancel', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialBuy(Map<String, Object?> body) async =>
      await _request('POST', 'api/social/orders', body) as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialOrders(
    int page, {
    String state = "all",
  }) async =>
      await _request('GET', 'api/social/orders?page=$page&state=$state')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialOrder(String id) async =>
      await _request('GET', 'api/social/orders/$id') as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialAction(
    String id,
    String operation,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/social/orders/$id/$operation', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> socialUploadProof(
    String order,
    String id,
    String revision,
    String name,
    Uint8List bytes,
  ) async {
    final request =
        http.MultipartRequest(
            'POST',
            base.replace(
              path:
                  '${base.path.replaceAll(RegExp(r'/$'), '')}/api/social/orders/$order/proof',
            ),
          )
          ..fields.addAll({'requestId': id, 'revision': revision})
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: name),
          );
    final result = await _mediaResponse(request);
    return jsonDecode(utf8.decode(result.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Uint8List> socialReadProof(String id) async => (await _mediaResponse(
    http.Request(
      'GET',
      base.replace(
        path:
            '${base.path.replaceAll(RegExp(r'/$'), '')}/api/social/proofs/$id',
      ),
    ),
  )).bodyBytes;
}
