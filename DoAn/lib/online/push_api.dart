part of 'online_api.dart';

extension PushApi on OnlineApi {
  Future<Map<String, dynamic>> pushRequest(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async => Map<String, dynamic>.from(
    await _request(method, 'api/push/$path', body) as Map,
  );
  Future<void> releasePush(String id, String secret, String binding) async {
    if (_closed) return;
    final endpoint = base.replace(
      path:
          '${base.path.replaceAll(RegExp(r'/$'), '')}/api/push/devices/$id/release',
    );
    // Deliberately no bearer: logout has already cleared it; the proof can only deactivate its binding.
    final response = await _client
        .post(
          endpoint,
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'secret': secret, 'bindingId': binding}),
        )
        .timeout(timeout);
    if (response.statusCode != 200 && response.statusCode != 404) {
      throw OnlineFailure(
        'Chưa hủy được đăng ký thiết bị.',
        status: response.statusCode,
        uncertain: true,
      );
    }
  }
}
