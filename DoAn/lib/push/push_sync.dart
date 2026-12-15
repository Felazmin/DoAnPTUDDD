import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../online/booking_sync.dart';
import '../online/online_api.dart';
import 'push_device.dart';

class PushSync extends ChangeNotifier with WidgetsBindingObserver {
  PushSync(this.sync, {required this.gateway, required this.store});
  final BookingSync sync;
  final PushDeviceGateway gateway;
  final PushDeviceStore store;
  void Function(PushTap tap, bool waitedForLogin)? onOpen;
  PushInstallation? installation;
  Map<String, dynamic>? status;
  bool nativeReady = false, allowedPermission = false, busy = false;
  String? error;
  String? _actor;
  int _epoch = -1;
  bool _started = false, _disposed = false, _refreshQueued = false;
  Future<void> _tail = Future.value();
  StreamSubscription<Set<String>>? _live;
  Map<String, Object?>? _pending;
  String? _pendingPath;
  PushTap? _tap;
  String? _tapOwner;
  bool _waited = false;
  bool get authenticated =>
      _actor != null && sync.user?.id == _actor && sync.sessionEpoch == _epoch;
  bool get enabled => status?['enabled'] == true;
  bool get registered =>
      status?['deviceRegistered'] == true &&
      installation?.owner == _actor &&
      status?['bindingId'] == installation?.binding;
  bool get ready =>
      nativeReady &&
      status?['ready'] == true &&
      gateway.projectId == status?['projectId'];
  bool get uncertain => _pending != null;
  bool valid(String? actor, int epoch) =>
      !_disposed &&
      actor != null &&
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch;
  Future<void> _queue(Future<void> Function() action) {
    final task = _tail.then((_) async {
      if (_disposed) return;
      final operationEpoch = sync.sessionEpoch;
      busy = true;
      notifyListeners();
      try {
        await action();
      } on OnlineFailure catch (e) {
        if (!_disposed && sync.sessionEpoch == operationEpoch) {
          if (e.status == 401) sync.clear();
          error = e.status == 401
              ? 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'
              : 'Chưa cập nhật được thông báo đẩy. Vui lòng thử lại.';
        }
      } catch (_) {
        if (!_disposed && sync.sessionEpoch == operationEpoch) {
          error = 'Chưa cập nhật được thông báo đẩy. Vui lòng thử lại.';
        }
      } finally {
        if (!_disposed && sync.sessionEpoch == operationEpoch) {
          busy = false;
          notifyListeners();
        }
      }
    });
    _tail = task;
    return task;
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    sync.addListener(_account);
    WidgetsBinding.instance.addObserver(this);
    _live = sync.realtime.events.listen((scopes) {
      if (scopes.contains('push') ||
          scopes.contains('resync') ||
          scopes.contains('access')) {
        unawaited(refresh());
      }
    });
    await _queue(() async {
      installation = await store.read() ?? PushInstallation.fresh();
      await store.save(installation!);
      nativeReady = await gateway.initialize(
        tokenChanged: () => unawaited(refresh()),
        foreground: _foreground,
        opened: _opened,
      );
      await _drainRelease();
    });
    _account();
  }

  void _account() {
    if (_disposed) return;
    if (_actor == sync.user?.id && _epoch == sync.sessionEpoch) return;
    final signedOut = _actor != null;
    _actor = sync.user?.id;
    _epoch = sync.sessionEpoch;
    status = null;
    error = null;
    _pending = null;
    _pendingPath = null;
    notifyListeners();
    final actor = _actor, epoch = _epoch;
    unawaited(
      _queue(() async {
        if (signedOut) {
          await _detach();
        }
        if (valid(actor, epoch)) {
          await _refresh(actor!, epoch);
        }
      }),
    );
  }

  Future<void> _drainRelease() async {
    final i = installation;
    if (i == null || i.releasePending == null) return;
    await sync.api.releasePush(i.id, i.secret, i.releasePending!);
    i.releasePending = null;
    await store.save(i);
  }

  Future<void> _detach() async {
    final i = installation;
    if (i == null) return;
    if (i.binding != null) i.releasePending = i.binding;
    i.owner = null;
    i.binding = null;
    _tap = null;
    _tapOwner = null;
    await store.save(i);
    try {
      await gateway.forgetToken();
    } catch (_) {}
    await gateway.clearDisplayed();
    try {
      await _drainRelease();
    } catch (_) {
      /* Durable proof retries next start/resume. */
    }
  }

  Future<void> refresh() async {
    if (!_started || _disposed || _refreshQueued) return;
    _refreshQueued = true;
    final actor = _actor, epoch = _epoch;
    try {
      await _queue(() async {
        if (valid(actor, epoch)) {
          await _refresh(actor!, epoch);
        } else {
          await _drainRelease();
        }
      });
    } finally {
      _refreshQueued = false;
    }
  }

  Future<void> _refresh(String actor, int epoch) async {
    final i = installation;
    if (i == null) return;
    if (i.owner != null && i.owner != actor) await _detach();
    if (!valid(actor, epoch)) return;
    final next = await sync.api.pushRequest(
      'GET',
      'status?installationId=${i.id}',
    );
    if (!valid(actor, epoch)) return;
    status = next;
    allowedPermission = nativeReady && await gateway.permission();
    if (!valid(actor, epoch)) return;
    if (!enabled) {
      if (i.owner == actor) await _detach();
      return;
    }
    if (_pending == null && ready && allowedPermission) {
      if (i.owner != null && i.owner != actor) await _detach();
      if (valid(actor, epoch)) await _register(actor, epoch);
    }
    _deliverTap();
  }

  Future<void> _register(String actor, int epoch) async {
    final i = installation!;
    final token = await gateway.token();
    if (!valid(actor, epoch)) return;
    if (token == null) {
      error = 'Thiết bị chưa sẵn sàng nhận thông báo đẩy.';
      return;
    }
    final data = await sync.api.pushRequest('POST', 'devices', {
      'requestId': const Uuid().v4(),
      'installationId': i.id,
      'secret': i.secret,
      'token': token,
      'projectId': gateway.projectId,
    });
    i.owner = actor;
    i.binding = data['bindingId'] as String;
    if (!valid(actor, epoch)) {
      // The server may have committed enrollment before this account signed out.
      // Revoke the returned binding with its proof, even though its bearer is gone.
      await _detach();
      return;
    }
    await store.save(i);
    final next = await sync.api.pushRequest(
      'GET',
      'status?installationId=${i.id}',
    );
    if (valid(actor, epoch)) {
      status = next;
      _deliverTap();
    }
  }

  Future<void> setEnabled(bool value) => _queue(() async {
    final actor = _actor, epoch = _epoch;
    if (!valid(actor, epoch) || _pending != null) return;
    error = null;
    if (value) {
      if (!ready) {
        error = 'Thông báo đẩy chưa được cấu hình cho ứng dụng.';
        return;
      }
      allowedPermission = await gateway.permission(request: true);
      if (!valid(actor, epoch)) return;
      if (!allowedPermission) {
        error = 'Chưa được cấp quyền thông báo trên thiết bị.';
        return;
      }
    }
    _pending = {
      'requestId': const Uuid().v4(),
      'enabled': value,
      'revision': status?['revision'] ?? '',
    };
    _pendingPath = 'preferences';
    await _submitPending(actor!, epoch);
  });
  Future<void> retry() => _queue(() async {
    final actor = _actor, epoch = _epoch;
    if (valid(actor, epoch)) await _submitPending(actor!, epoch);
  });
  Future<void> _submitPending(String actor, int epoch) async {
    final body = _pending;
    if (body == null) {
      await _refresh(actor, epoch);
      return;
    }
    try {
      await sync.api.pushRequest('PUT', _pendingPath!, body);
    } on OnlineFailure catch (e) {
      if (valid(actor, epoch) && !e.uncertain) {
        _pending = null;
        _pendingPath = null;
      }
      rethrow;
    }
    if (!valid(actor, epoch)) return;
    final enable = body['enabled'] == true;
    _pending = null;
    _pendingPath = null;
    if (!enable) await _detach();
    await _refresh(actor, epoch);
  }

  Future<void> test() => _queue(() async {
    final actor = _actor, epoch = _epoch;
    if (!valid(actor, epoch) || !registered || !enabled) return;
    await sync.api.pushRequest('POST', 'test', {
      'requestId': const Uuid().v4(),
    });
    if (valid(actor, epoch)) {
      error = 'Đã xếp hàng thông báo kiểm tra. Chờ thiết bị nhận thông báo.';
    }
  });
  void _foreground(PushTap tap) {
    if (authenticated &&
        enabled &&
        registered &&
        tap.bindingId == installation?.binding) {
      unawaited(gateway.show(tap).catchError((Object _) {}));
    }
  }

  void _opened(PushTap tap) {
    if (installation?.binding != tap.bindingId || installation?.owner == null) {
      return;
    }
    _tap = tap;
    _tapOwner = installation!.owner;
    _waited = !authenticated;
    _deliverTap();
  }

  void _deliverTap() {
    final tap = _tap;
    if (tap == null || !authenticated) return;
    if (installation?.owner != _actor || _tapOwner != _actor) {
      _tap = null;
      return;
    }
    _tap = null;
    onOpen?.call(tap, _waited);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    sync.removeListener(_account);
    if (_started) WidgetsBinding.instance.removeObserver(this);
    unawaited(_live?.cancel());
    unawaited(gateway.dispose());
    super.dispose();
  }
}
