part of 'online_api.dart';

extension ReportsRealtimeApi on OnlineApi {
  Future<Map<String, dynamic>> systemReport(
    DateTime from,
    DateTime to, {
    String? venue,
    String? sport,
  }) async => Map<String, dynamic>.from(
    await _request(
      'GET',
      'api/reports/summary?${Uri(queryParameters: {'from': from.toIso8601String().substring(0, 10), 'to': to.toIso8601String().substring(0, 10), 'venue': ?venue, 'sport': ?sport}).query}',
    ) as Map,
  );

  signalr.HubConnection updatesConnection() {
    final generation = _authGeneration;
    return signalr.HubConnectionBuilder()
        .withUrl(
          base
              .replace(
                path: '${base.path.replaceAll(RegExp(r'/$'), '')}/hubs/updates',
              )
              .toString(),
          options: signalr.HttpConnectionOptions(
            transport: signalr.HttpTransportType.WebSockets,
            requestTimeout: 12000,
            accessTokenFactory: () async {
              if (_accessExpiry != null &&
                  _accessExpiry!.isBefore(
                    DateTime.now().add(const Duration(seconds: 30)),
                  )) {
                await ensureSession();
              }
              if (_closed || generation != _authGeneration || _token == null) {
                throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
              }
              return _token!;
            },
          ),
        )
        .build();
  }
}
