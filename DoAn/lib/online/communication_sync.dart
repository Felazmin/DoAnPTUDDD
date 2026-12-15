import 'realtime_sync.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../chat/demo_voice.dart';
import 'booking_sync.dart';
import 'online_api.dart';

String communicationId() => const Uuid().v4();
String canonicalFavorite(String id) =>
    id == 'cong-thuong' ? 'cong-thuong-api' : id;
String appFavorite(String id) => id == 'cong-thuong-api' ? 'cong-thuong' : id;
List<Map<String, dynamic>> communicationItems(Map<String, dynamic> page) =>
    (page['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

class FavoriteCommand {
  FavoriteCommand(this.venueId, this.favorite) : requestId = communicationId();
  final String venueId, requestId;
  final bool favorite;
  bool busy = false;
}

/// Memory only; never serializes private data into demo snapshots or SQLite.
class CommunicationSync extends ChangeNotifier with WidgetsBindingObserver {
  CommunicationSync(this.sync) {
    sync.addListener(_account);
    _account();
  }
  final BookingSync sync;
  String? actor;
  int epoch = -1;
  bool _disposed = false;
  Set<String> favorites = {};
  final Map<String, FavoriteCommand> favoriteCommands = {};
  int unreadChats = 0, unreadNotices = 0;
  String? error;
  bool loading = false;
  int _refreshVersion = 0;
  Future<void>? _inFlight;
  Timer? _poll;
  LiveRefreshBinding? _liveBinding;
  int _watchers = 0;
  bool get authenticated => actor != null && valid(actor, epoch);
  bool valid(String? id, int version) =>
      !_disposed &&
      id != null &&
      sync.user?.id == id &&
      sync.sessionEpoch == version;
  void _account() {
    if (actor == sync.user?.id && epoch == sync.sessionEpoch) {
      return;
    }
    actor = sync.user?.id;
    epoch = sync.sessionEpoch;
    _refreshVersion++;
    _inFlight = null;
    _poll?.cancel();
    favorites = {};
    favoriteCommands.clear();
    unreadChats = unreadNotices = 0;
    error = null;
    loading = false;
    notifyListeners();
    if (actor != null) {
      _startPoll();
      unawaited(refresh());
    }
  }

  void retain() {
    if (_disposed) return;
    if (_watchers++ == 0) {
      WidgetsBinding.instance.addObserver(this);
      _liveBinding = LiveRefreshBinding(
        sync.realtime,
        active: () => authenticated && foreground,
        isBusy: () => _inFlight != null,
        refresh: refresh,
        scopes: const {'communication'},
      );
    }
    _startPoll();
  }

  void release() {
    if (_disposed || _watchers == 0) return;
    if (--_watchers == 0) {
      _poll?.cancel();
      WidgetsBinding.instance.removeObserver(this);
      _liveBinding?.dispose();
      _liveBinding = null;
    }
  }

  bool get foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  void _startPoll() {
    _poll?.cancel();
    if (_watchers == 0 || !authenticated || !foreground) {
      return;
    }
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if ((_liveBinding?.allowSafetyPoll ?? !sync.realtime.connected) &&
          authenticated &&
          foreground &&
          _inFlight == null) {
        unawaited(refresh());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _poll?.cancel();
    if (state == AppLifecycleState.resumed && authenticated) {
      _startPoll();
      unawaited(refresh());
    }
  }

  Future<void> refresh() {
    final active = _inFlight;
    if (active != null) {
      return active;
    }
    final task = _load();
    _inFlight = task;
    return task.whenComplete(() {
      if (identical(_inFlight, task)) {
        _inFlight = null;
      }
    });
  }

  Future<void> _load() async {
    final id = actor, version = epoch, request = ++_refreshVersion;
    if (!valid(id, version)) {
      return;
    }
    loading = true;
    notifyListeners();
    final errors = <String>[];
    Future<void> module(
      String label,
      String path,
      void Function(Map<String, dynamic>) accept,
    ) async {
      try {
        final result = await sync.api.communication('GET', path);
        if (valid(id, version) && request == _refreshVersion) {
          accept(result);
        }
      } catch (e) {
        errors.add('$label: $e');
      }
    }

    await Future.wait([
      module('Sân yêu thích', 'favorites', (j) {
        favorites = communicationItems(j)
            .map((e) => canonicalFavorite(e['venueId'] as String))
            .toSet();
      }),
      module('Tin nhắn', 'conversations?page=1', (j) {
        unreadChats = (j['unread'] as num?)?.toInt() ?? 0;
      }),
      module('Thông báo', 'notices?page=1&state=all', (j) {
        unreadNotices = (j['unread'] as num?)?.toInt() ?? 0;
      }),
    ]);
    if (!valid(id, version) || request != _refreshVersion) {
      return;
    }
    loading = false;
    error = errors.isEmpty ? null : errors.join('\n');
    notifyListeners();
  }

  void updateCounts({int? chats, int? notices}) {
    if (!authenticated) {
      return;
    }
    if (chats != null) unreadChats = chats;
    if (notices != null) unreadNotices = notices;
    notifyListeners();
  }

  Future<void> setFavorite(String venue, bool favorite) async {
    final id = actor, version = epoch, key = canonicalFavorite(venue);
    if (!valid(id, version)) {
      throw const OnlineFailure('Vui lòng đăng nhập để lưu sân yêu thích.');
    }
    final command = favoriteCommands.putIfAbsent(
      key,
      () => FavoriteCommand(key, favorite),
    );
    if (command.busy) {
      return;
    }
    // An uncertain retry always sends the original explicit state and UUID.
    command.busy = true;
    _inFlight = null;
    loading = false;
    _refreshVersion++;
    notifyListeners();
    try {
      final result = await sync.api.communication('POST', 'favorites', {
        'requestId': command.requestId,
        'venueId': key,
        'favorite': command.favorite,
      });
      if (!valid(id, version)) {
        return;
      }
      if (result['favorite'] == true) {
        favorites.add(key);
      } else {
        favorites.remove(key);
      }
      favoriteCommands.remove(key);
      error = null;
    } catch (e) {
      if (valid(id, version)) {
        error = '$e';
        if (e is OnlineFailure && !e.uncertain) favoriteCommands.remove(key);
      }
      rethrow;
    } finally {
      if (valid(id, version)) {
        command.busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _liveBinding?.dispose();
    _poll?.cancel();
    if (_watchers > 0) WidgetsBinding.instance.removeObserver(this);
    _watchers = 0;
    sync.removeListener(_account);
    favorites.clear();
    favoriteCommands.clear();
    super.dispose();
  }
}

/// One immutable logical send, including independent upload and send replay IDs.
class ChatDraft {
  ChatDraft({required this.text, Uint8List? bytes, this.voice = false})
    : bytes = bytes == null ? null : Uint8List.fromList(bytes),
      requestId = communicationId(),
      uploadId = communicationId() {
    if (text.length > 2000 || (text.trim().isEmpty && bytes == null)) {
      throw const OnlineFailure('Nhập từ 1 đến 2000 ký tự hoặc chọn tệp.');
    }
    if (bytes != null) {
      if (voice) {
        voiceDurationMillis(bytes);
      } else if (bytes.length > 400000 || !_image(bytes)) {
        throw const OnlineFailure('Chọn ảnh JPEG hoặc PNG tối đa 400 KB.');
      }
    }
  }
  static bool _image(Uint8List b) =>
      b.length >= 8 &&
      ((b[0] == 255 && b[1] == 216 && b[2] == 255) ||
          b.take(8).toList().join(',') == '137,80,78,71,13,10,26,10');
  final String text, requestId, uploadId;
  final Uint8List? bytes;
  final bool voice;
  String? attachmentId;
  String? _conversation;
  int? _epoch;
  OnlineApi? _api;
  Future<Map<String, dynamic>> send(OnlineApi api, String conversation) async {
    _conversation ??= conversation;
    _epoch ??= api.communicationEpoch;
    _api ??= api;
    if (_conversation != conversation ||
        _epoch != api.communicationEpoch ||
        !identical(_api, api)) {
      throw const OnlineFailure(
        'Yêu cầu gửi thuộc cuộc trò chuyện hoặc phiên đăng nhập khác.',
      );
    }
    final epoch = api.communicationEpoch;
    if (bytes != null && attachmentId == null) {
      final file = await api.uploadChatFile(
        conversation,
        uploadId,
        voice
            ? 'ghi-am.wav'
            : bytes![0] == 255
            ? 'anh.jpg'
            : 'anh.png',
        bytes!,
      );
      attachmentId = file['id'] as String;
    }
    if (epoch != api.communicationEpoch) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    final result = await api.communication(
      'POST',
      'conversations/$conversation/messages',
      {'requestId': requestId, 'text': text, 'attachmentId': attachmentId},
    );
    return result['message'] is Map
        ? Map<String, dynamic>.from(result['message'] as Map)
        : result;
  }
}

class ChatTimeline {
  List<Map<String, dynamic>> messages = [];
  int peerReadThrough = 0;
  int get latestFetched => messages.fold(
    0,
    (n, m) =>
        (m['sequence'] as num).toInt() > n ? (m['sequence'] as num).toInt() : n,
  );
  int get oldestFetched =>
      messages.isEmpty ? 0 : (messages.first['sequence'] as num).toInt();
  void merge(Map<String, dynamic> page) {
    final merged = {for (final m in messages) m['id']: m};
    for (final m in communicationItems(page)) {
      merged[m['id']] = m;
    }
    messages = merged.values.toList()
      ..sort((a, b) => (a['sequence'] as num).compareTo(b['sequence'] as num));
    final read = (page['peerReadThrough'] as num?)?.toInt() ?? 0;
    if (read > peerReadThrough) peerReadThrough = read;
  }
}
