part of 'online_api.dart';

/// Private communication requests retain the authentication epoch across I/O.
extension CommunicationApi on OnlineApi {
  int get communicationEpoch => _authGeneration;
  Future<Map<String, dynamic>> communication(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    if (_token == null) throw const OnlineFailure('Vui lòng đăng nhập.');
    final epoch = _authGeneration;
    final result = await _request(method, 'api/communication/$path', body);
    if (_closed || epoch != _authGeneration) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    return Map<String, dynamic>.from(result as Map);
  }

  Uri _communicationFileUri(String path) => base.replace(
    path: '${base.path.replaceAll(RegExp(r'/$'), '')}/api/communication/$path',
  );

  Future<Map<String, dynamic>> uploadChatFile(
    String conversation,
    String requestId,
    String name,
    Uint8List bytes,
  ) async {
    if (_token == null) throw const OnlineFailure('Vui lòng đăng nhập.');
    final request =
        http.MultipartRequest(
            'POST',
            _communicationFileUri(
              'conversations/${Uri.encodeComponent(conversation)}/files',
            ),
          )
          ..fields['requestId'] = requestId
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: name),
          );
    final response = await _mediaResponse(request);
    return Map<String, dynamic>.from(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map,
    );
  }

  Future<Uint8List> readChatFile(String id) async {
    if (_token == null) throw const OnlineFailure('Vui lòng đăng nhập.');
    return (await _mediaResponse(
      http.Request(
        'GET',
        _communicationFileUri('files/${Uri.encodeComponent(id)}'),
      ),
    )).bodyBytes;
  }
}
