import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../online/online_api.dart';
import 'demo_session.dart';

abstract interface class SessionVault {
  Future<String?> read();
  Future<void> write(String? value);
}

class SecureSessionVault implements SessionVault {
  SecureSessionVault(String api)
    : key = 'sportmatch_device_session_${base64Url.encode(utf8.encode(api))}';
  final String key;
  final storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  @override
  Future<String?> read() => storage.read(key: key);
  @override
  Future<void> write(String? value) => value == null
      ? storage.delete(key: key)
      : storage.write(key: key, value: value);
}

abstract interface class FirebaseTokenSource {
  Future<String> token(String project, String uid);
}

class NativeFirebaseTokenSource implements FirebaseTokenSource {
  @override
  Future<String> token(String project, String uid) async {
    try {
      final app = await Firebase.initializeApp();
      if (app.options.projectId != project) {
        throw const OnlineFailure(
          'Dự án Firebase không khớp.',
          status: 401,
          code: 'session_expired',
        );
      }
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != uid) {
        throw const OnlineFailure(
          'Cần đăng nhập Firebase lại.',
          status: 401,
          code: 'session_expired',
        );
      }
      final value = await user.getIdToken(true);
      if (value == null) {
        throw const OnlineFailure(
          'Không lấy được phiên Firebase.',
          status: 401,
          code: 'session_expired',
        );
      }
      return value;
    } on FirebaseAuthException catch (e) {
      final expired = const {
        'user-disabled',
        'user-not-found',
        'user-token-expired',
        'invalid-user-token',
        'invalid-credential',
      }.contains(e.code);
      throw OnlineFailure(
        expired
            ? 'Phiên Firebase đã hết hiệu lực. Vui lòng đăng nhập lại.'
            : 'Chưa kết nối được Firebase. Vui lòng thử lại.',
        status: expired ? 401 : 503,
        code: expired ? 'session_expired' : 'firebase_unavailable',
      );
    }
  }
}

class FirebaseSessionLifecycle with WidgetsBindingObserver {
  FirebaseSessionLifecycle(
    this.session, {
    required this.vault,
    required this.source,
    this.releaseVault,
  }) {
    api.onSessionCreated = _created;
    api.onSessionCleared = _cleared;
    api.sessionRenewer = renew;
    api.onSessionInvalid = expire;
  }
  final DemoSession session;
  final SessionVault vault;
  final SessionVault? releaseVault;
  Future<void> _releases = Future.value();
  final FirebaseTokenSource source;
  OnlineApi get api => session.bookingSync!.api;
  Future<void> _writes = Future.value();
  Map<String, dynamic>? _grant;
  bool disposed = false, started = false;
  Timer? timer;
  String? error;
  void _write(String? value) {
    _writes = _writes.catchError((Object _) {}).then((_) => vault.write(value));
    unawaited(
      _writes.catchError((Object _) {
        error = 'Chưa lưu được phiên bảo mật. Đăng nhập lại khi mở ứng dụng.';
      }),
    );
  }

  void _created(Map<String, dynamic> value) {
    if (disposed) return;
    _grant = Map.from(value)..['apiBase'] = api.base.toString();
    _write(jsonEncode(_grant));
  }

  void _cleared(Map<String, dynamic>? old) {
    if (disposed) return;
    final previous = old ?? _grant;
    _grant = null;
    _write(null);
    if (previous != null) _queueRelease(previous);
  }

  void _queueRelease(Map<String, dynamic>? grant) {
    _releases = _releases.catchError((Object _) {}).then((_) async {
      if (releaseVault == null) {
        if (grant != null) await api.revokeDeviceSession(grant);
        return;
      }
      final raw = await releaseVault!.read();
      final pending = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
      if (grant != null &&
          !pending.any((g) => g['refreshToken'] == grant['refreshToken'])) {
        pending.add(grant);
      }
      await releaseVault!.write(jsonEncode(pending));
      for (var i = 0; i < 5 && pending.isNotEmpty; i++) {
        await api.revokeDeviceSession(pending.first);
        pending.removeAt(0);
        await releaseVault!.write(pending.isEmpty ? null : jsonEncode(pending));
      }
    });
    unawaited(_releases.catchError((Object _) {}));
  }

  void expire() {
    if (disposed) return;
    session.logout();
  }

  Future<void> renew() async {
    if (session.firebaseActionBusy) {
      throw const OnlineFailure(
        'Đang xác thực tài khoản. Vui lòng hoàn tất rồi thử lại.',
        status: 503,
        code: 'auth_busy',
      );
    }
    final grant = _grant ?? api.sessionGrant;
    final generation = api.authGeneration;
    if (disposed || grant == null) {
      throw const OnlineFailure(
        'Vui lòng đăng nhập lại.',
        status: 401,
        code: 'session_expired',
      );
    }
    try {
      String? token;
      if (grant['firebaseUid'] is String) {
        token = await source.token(
          grant['projectId'] as String,
          grant['firebaseUid'] as String,
        );
      }
      if (disposed || generation != api.authGeneration) {
        throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
      }
      await api.refreshDeviceSession(grant, idToken: token);
    } on OnlineFailure catch (e) {
      if (!disposed && generation == api.authGeneration && e.status == 401) {
        expire();
      }
      rethrow;
    }
  }

  Future<void> restore() async {
    if (session.firebaseActionBusy) return;
    final epoch = session.bookingSync!.sessionEpoch,
        generation = api.authGeneration;
    try {
      await _writes.catchError((Object _) {});
      final raw = await vault.read();
      if (disposed ||
          generation != api.authGeneration ||
          session.bookingSync!.user != null ||
          raw == null) {
        return;
      }
      final value = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (value['apiBase'] != api.base.toString() ||
          value['refreshToken'] is! String) {
        _write(null);
        return;
      }
      _grant = value;
      await api.ensureSession();
      if (disposed ||
          session.firebaseActionBusy ||
          generation != api.authGeneration) {
        return;
      }
      final user = await api.me();
      if (disposed ||
          generation != api.authGeneration ||
          user.id != value['userId'] ||
          user.role != value['role']) {
        return;
      }
      session.restoreServerIdentity(user, epoch);
      error = null;
    } on OnlineFailure catch (e) {
      if (!disposed) {
        error = e.status == 401
            ? 'Phiên cũ đã hết hiệu lực. Vui lòng đăng nhập lại.'
            : 'Chưa khôi phục được phiên. Kiểm tra kết nối rồi mở lại ứng dụng.';
      }
    } catch (_) {
      if (!disposed) {
        error = 'Không đọc được phiên bảo mật. Vui lòng đăng nhập lại.';
        _write(null);
      }
    }
  }

  Future<void> start() async {
    if (started || disposed) return;
    started = true;
    WidgetsBinding.instance.addObserver(this);
    _queueRelease(null);
    await session.initialize();
    while (session.loading && !disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (!session.initialized) return;
    if (disposed) return;
    await restore();
    timer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => unawaited(check()),
    );
  }

  Future<void> check() async {
    if (session.firebaseActionBusy) return;
    _queueRelease(null);
    if (disposed) return;
    if (session.bookingSync!.user == null) {
      await restore();
      return;
    }
    try {
      await api.ensureSession();
    } catch (_) {
      /* A network failure keeps the session for a later retry. */
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  void dispose() {
    disposed = true;
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    api.sessionRenewer = null;
    api.onSessionCreated = null;
    api.onSessionCleared = null;
    api.onSessionInvalid = null;
  }
}
