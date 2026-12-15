import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:signalr_netcore/hub_connection.dart' show HubConnection;

import 'booking_sync.dart';
import 'online_api.dart';

abstract interface class LiveConnection {
  Future<void> start(
    void Function(Map<String, dynamic>) receive,
    void Function() closed,
  );
  Future<void> stop();
}

typedef LiveConnectionFactory = LiveConnection Function(OnlineApi api);

class SignalRConnection implements LiveConnection {
  SignalRConnection(OnlineApi api) : hub = api.updatesConnection();
  final HubConnection hub;
  @override
  Future<void> start(
    void Function(Map<String, dynamic>) receive,
    void Function() closed,
  ) async {
    hub.on('Changed', (List<Object?>? args) {
      if (args?.length == 1 && args!.first is Map) {
        receive(Map<String, dynamic>.from(args.first as Map));
      }
    });
    hub.onclose(({Exception? error}) => closed());
    await hub.start();
  }

  @override
  Future<void> stop() => hub.stop();
}

/// Owns one SignalR connection per authenticated app session. Hints never contain domain records.
/// A fresh REST read on connect/resume recovers events missed while disconnected.
class RealtimeSync extends ChangeNotifier with WidgetsBindingObserver {
  RealtimeSync(this.sync, {LiveConnectionFactory? factory})
    : _factory = factory ?? SignalRConnection.new {
    sync.addListener(_account);
  }
  final BookingSync sync;
  final LiveConnectionFactory _factory;
  final _events = StreamController<Set<String>>.broadcast(sync: true);
  Stream<Set<String>> get events => _events.stream;
  String? _actor;
  int _epoch = -1,
      _generation = 0,
      _watchers = 0,
      _attempt = 0,
      _lastSequence = 0;
  bool _disposed = false, connected = false, _opening = false;
  LiveConnection? _connection;
  Timer? _retry, _debounce;
  final _pending = <String>{};
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _wanted =>
      !_disposed &&
      sync.api.realtimeEnabled &&
      _watchers > 0 &&
      _foreground &&
      _actor != null &&
      sync.user?.id == _actor &&
      sync.sessionEpoch == _epoch;
  void retain() {
    if (_disposed) return;
    if (_watchers++ == 0) WidgetsBinding.instance.addObserver(this);
    _account();
    if (_wanted && !connected && !_opening) unawaited(_open());
  }

  void release() {
    if (_disposed || _watchers == 0) return;
    if (--_watchers == 0) {
      WidgetsBinding.instance.removeObserver(this);
      _stop();
    }
  }

  void _account() {
    if (_actor == sync.user?.id && _epoch == sync.sessionEpoch) return;
    _stop();
    _actor = sync.user?.id;
    _epoch = sync.sessionEpoch;
    _attempt = 0;
    if (_wanted) unawaited(_open());
  }

  void _stop() {
    _generation++;
    _opening = false;
    _retry?.cancel();
    _debounce?.cancel();
    _debounce = null;
    _pending.clear();
    _lastSequence = 0;
    final previous = _connection;
    _connection = null;
    if (connected) {
      connected = false;
      if (!_disposed) notifyListeners();
    }
    if (previous != null) unawaited(previous.stop().catchError((_) {}));
  }

  Future<void> _open() async {
    if (!_wanted || connected || _opening) return;
    final generation = _generation;
    _opening = true;
    LiveConnection? connection;
    bool valid() => _wanted && generation == _generation;
    try {
      // Also revalidates revoked/expired bearer before reconnecting a persistent transport.
      final user = await sync.api.me();
      if (!valid()) return;
      sync.replaceAccount(user);
      _lastSequence = 0;
      connection = _factory(sync.api);
      _connection = connection;
      await connection.start(
        (message) {
          if (!valid() || !identical(_connection, connection)) return;
          final sequence = (message['sequence'] as num?)?.toInt();
          final scope = message['scope'];
          if (sequence == null || sequence <= _lastSequence || scope is! String) {
            return;
          }
          _lastSequence = sequence;
          _pending.add(scope);
          _debounce ??= Timer(const Duration(milliseconds: 150), () {
            _debounce = null;
            if (!valid()) return;
            final scopes = Set<String>.of(_pending);
            _pending.clear();
            if (scopes.contains('access')) {
              unawaited(_refreshAccess(generation));
            }
            _events.add(scopes);
          });
        },
        () {
          if (!valid() || !identical(_connection, connection)) return;
          _connection = null;
          connected = false;
          _opening = false;
          notifyListeners();
          _schedule();
        },
      );
      if (!valid() || !identical(_connection, connection)) {
        await connection.stop();
        return;
      }
      _opening = false;
      connected = true;
      _attempt = 0;
      notifyListeners();
      _events.add({'resync'});
    } catch (e) {
      if (connection != null) unawaited(connection.stop().catchError((_) {}));
      if (!valid()) return;
      _connection = null;
      _opening = false;
      connected = false;
      notifyListeners();
      if (e is OnlineFailure && e.status == 401) {
        sync.clear();
      } else {
        _schedule();
      }
    }
  }

  Future<void> _refreshAccess(int generation) async {
    try {
      final user = await sync.api.me();
      if (_wanted && generation == _generation) sync.replaceAccount(user);
    } on OnlineFailure catch (e) {
      if (_wanted && generation == _generation && e.status == 401) sync.clear();
    } catch (_) {}
  }

  void _schedule() {
    if (!_wanted) return;
    _retry?.cancel();
    const seconds = [1, 2, 5, 10, 30];
    _retry = Timer(Duration(seconds: seconds[(_attempt++).clamp(0, 4)]), () {
      if (_wanted) unawaited(_open());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _stop();
    if (state == AppLifecycleState.resumed && _wanted) unawaited(_open());
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    if (_watchers > 0) WidgetsBinding.instance.removeObserver(this);
    sync.removeListener(_account);
    unawaited(_events.close());
    super.dispose();
  }
}

/// Coalesces bursts and reruns after an in-flight read, without creating parallel fetches.
class LiveRefreshBinding {
  LiveRefreshBinding(
    this.realtime, {
    required this.active,
    required this.refresh,
    this.scopes = const {},
    this.isBusy,
  }) {
    realtime.retain();
    _subscription = realtime.events.listen((changed) {
      if (changed.contains('resync') ||
          changed.contains('access') ||
          scopes.isEmpty ||
          changed.any(scopes.contains)) {
        if (active()) {
          _dirty = true;
          unawaited(_run());
        }
      }
    });
  }
  final RealtimeSync realtime;
  final bool Function() active;
  final Future<void> Function() refresh;
  final Set<String> scopes;
  final bool Function()? isBusy;
  late final StreamSubscription<Set<String>> _subscription;
  Timer? _deferred;
  DateTime _lastLoaded = DateTime.now();
  bool _disposed = false, _running = false, _dirty = false;
  bool get allowSafetyPoll {
    if (!realtime._foreground) return false;
    if (!realtime.connected) return true;
    if (DateTime.now().difference(_lastLoaded) < const Duration(seconds: 30)) {
      return false;
    }
    _lastLoaded = DateTime.now();
    return true;
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      while (!_disposed && _dirty && active() && realtime._foreground) {
        if (isBusy?.call() == true) {
          _deferred?.cancel();
          _deferred = Timer(
            const Duration(milliseconds: 200),
            () => unawaited(_run()),
          );
          break;
        }
        _dirty = false;
        _lastLoaded = DateTime.now();
        try {
          await refresh();
        } catch (_) {
          /* The owning screen renders read failures. */
        }
      }
    } finally {
      _running = false;
    }
  }

  void dispose() {
    _disposed = true;
    _deferred?.cancel();
    unawaited(_subscription.cancel());
    realtime.release();
  }
}
