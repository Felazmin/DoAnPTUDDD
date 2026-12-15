part of 'online_api.dart';

extension TournamentApi on OnlineApi {
  Future<List<Map<String, dynamic>>> tournamentEvents(
    String? venue,
    DateTime day,
  ) async => (await _request(
    'GET',
    'api/tournaments/events?from=${day.toIso8601String().split('T').first}&to=${day.toIso8601String().split('T').first}${venue == null ? '' : '&venue=${Uri.encodeComponent(venue)}'}',
  ) as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> tournamentEvent(String id) async =>
      await _request('GET', 'api/tournaments/events/$id')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentManageEvents(int page) async =>
      await _request('GET', 'api/tournaments/manage/events?page=$page')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentSaveEvent(
    String? id,
    Map<String, Object?> body,
  ) async => await _request(
    id == null ? 'POST' : 'PUT',
    id == null ? 'api/tournaments/events' : 'api/tournaments/events/$id',
    body,
  ) as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentCancelEvent(
    String id,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/tournaments/events/$id/cancel', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentBuy(Map<String, Object?> body) async =>
      await _request('POST', 'api/tournaments/orders', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentOrders(
    int page, {
    String state = "all",
  }) async =>
      await _request('GET', 'api/tournaments/orders?page=$page&state=$state')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentOrder(String id) async =>
      await _request('GET', 'api/tournaments/orders/$id')
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentAction(
    String id,
    String operation,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/tournaments/orders/$id/$operation', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentUploadProof(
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
                  '${base.path.replaceAll(RegExp(r'/$'), '')}/api/tournaments/orders/$order/proof',
            ),
          )
          ..fields.addAll({'requestId': id, 'revision': revision})
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: name),
          );
    final result = await _mediaResponse(request);
    return jsonDecode(utf8.decode(result.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Uint8List> tournamentReadProof(
    String id,
  ) async => (await _mediaResponse(
    http.Request(
      'GET',
      base.replace(
        path:
            '${base.path.replaceAll(RegExp(r'/$'), '')}/api/tournaments/proofs/$id',
      ),
    ),
  )).bodyBytes;

  Future<Map<String, dynamic>> tournamentMatches(
    String event, {
    bool mine = false,
  }) async =>
      await _request('GET', 'api/tournaments/events/$event/matches?mine=$mine')
          as Map<String, dynamic>;
  Future<List<Map<String, dynamic>>> tournamentStandings(String event) async =>
      (await _request('GET', 'api/tournaments/events/$event/standings') as List)
          .cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> tournamentSaveMatch(
    String event,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/tournaments/events/$event/matches', body)
          as Map<String, dynamic>;
  Future<Map<String, dynamic>> tournamentMatchAction(
    String id,
    String action,
    Map<String, Object?> body,
  ) async =>
      await _request('POST', 'api/tournaments/matches/$id/$action', body)
          as Map<String, dynamic>;
}
