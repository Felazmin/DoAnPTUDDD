part of 'online_api.dart';

class OnlineMedia {
  OnlineMedia.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['fileName'] as String,
      mime = j['contentType'] as String,
      kind = j['kind'] as String,
      size = j['size'] as int,
      revision = j['revision'] as String;
  final String id, name, mime, kind, revision;
  final int size;
  bool get pdf => mime == 'application/pdf';
}

class MediaCollection {
  MediaCollection.fromJson(Map<String, dynamic> j)
    : revision = j['targetRevision'] as String,
      coverId = j['coverId'] as String?,
      avatar = j['avatar'] is Map
          ? OnlineMedia.fromJson(Map<String, dynamic>.from(j['avatar'] as Map))
          : null,
      photos = (j['photos'] as List? ?? [])
          .map((x) => OnlineMedia.fromJson(Map<String, dynamic>.from(x as Map)))
          .toList(),
      documents = (j['documents'] as List? ?? [])
          .map((x) => OnlineMedia.fromJson(Map<String, dynamic>.from(x as Map)))
          .toList();
  final String revision;
  final String? coverId;
  final OnlineMedia? avatar;
  final List<OnlineMedia> photos, documents;
}

extension MediaApi on OnlineApi {
  String mediaUrl(String id) {
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id)) {
      throw const OnlineFailure('Mã tệp không hợp lệ.');
    }
    return base
        .replace(
          path: '${base.path.replaceAll(RegExp(r'/$'), '')}/api/media/$id',
        )
        .toString();
  }

  Future<MediaCollection> mediaCollection([String? venue]) async =>
      MediaCollection.fromJson(
        await _request(
          'GET',
          venue == null
              ? 'api/media/avatar'
              : 'api/owner/venues/${Uri.encodeComponent(venue)}/media',
        ) as Map<String, dynamic>,
      );
  Future<http.Response> _mediaResponse(http.BaseRequest request) async {
    if (_closed) {
      throw const OnlineFailure('Phiên kết nối đã đóng.');
    }
    final generation = _authGeneration;
    if (_token != null) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    try {
      final response = await (() async {
        final streamed = await _client.send(request);
        final bytes = BytesBuilder(copy: false);
        var count = 0;
        await for (final chunk in streamed.stream) {
          count += chunk.length;
          if (count > 12 * 1024 * 1024) {
            throw const OnlineFailure('Phản hồi tệp quá lớn.');
          }
          bytes.add(chunk);
        }
        return http.Response.bytes(
          bytes.takeBytes(),
          streamed.statusCode,
          headers: streamed.headers,
        );
      })().timeout(timeout);
      if (generation != _authGeneration || _closed) {
        throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        dynamic data;
        try {
          data = jsonDecode(utf8.decode(response.bodyBytes));
        } catch (_) {}
        final message = switch (response.statusCode) {
          401 => 'Phiên đăng nhập đã hết hạn.',
          403 => 'Bạn không có quyền thao tác tệp này.',
          404 => 'Tệp không tồn tại hoặc không được phép truy cập.',
          413 => 'Tệp quá lớn. Ảnh tối đa 5 MB, PDF tối đa 10 MB.',
          429 => 'Bạn tải tệp quá nhanh. Thử lại sau một phút.',
          _ =>
            data is Map && data['message'] is String
                ? data['message'] as String
                : 'Không xử lý được tệp. Tải lại danh sách trước khi thử lại.',
        };
        throw OnlineFailure(
          message,
          status: response.statusCode,
          uncertain: response.statusCode >= 500,
        );
      }
      return response;
    } on TimeoutException {
      throw const OnlineFailure(
        'Chưa nhận được kết quả tải tệp. Thử lại giữ nguyên yêu cầu.',
        uncertain: true,
      );
    } on http.ClientException {
      throw const OnlineFailure(
        'Không kết nối được máy chủ tệp. Thử lại giữ nguyên yêu cầu.',
        uncertain: true,
      );
    }
  }

  Future<void> uploadMedia({
    String? venue,
    required String kind,
    required String requestId,
    required String revision,
    required String name,
    required Uint8List bytes,
  }) async {
    final path = venue == null
        ? 'api/media/avatar'
        : 'api/owner/venues/${Uri.encodeComponent(venue)}/media/$kind';
    final request =
        http.MultipartRequest(
            'POST',
            base.replace(
              path: '${base.path.replaceAll(RegExp(r'/$'), '')}/$path',
            ),
          )
          ..fields.addAll({'requestId': requestId, 'revision': revision})
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: name),
          );
    await _mediaResponse(request);
  }

  Future<Uint8List> readMedia(String id) async =>
      (await _mediaResponse(http.Request('GET', Uri.parse(mediaUrl(id)))))
          .bodyBytes;
  Future<void> deleteMedia(OnlineMedia file, String targetRevision) async {
    await _request(
      'DELETE',
      'api/media/${file.id}?revision=${Uri.encodeComponent(file.revision)}&targetRevision=${Uri.encodeComponent(targetRevision)}',
    );
  }

  Future<void> setMediaCover(String venue, String id, String revision) async {
    await _request(
      'POST',
      'api/owner/venues/${Uri.encodeComponent(venue)}/media/$id/cover',
      {'revision': revision},
    );
  }
}
