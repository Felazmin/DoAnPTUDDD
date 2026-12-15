import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import 'online_api.dart';
import 'realtime_sync.dart';

/// Read-only presentation state: API failures never fall back to local fixtures.
class ApiSnapshot extends StatefulWidget {
  const ApiSnapshot({
    super.key,
    required this.session,
    required this.role,
    required this.load,
    required this.builder,
    this.identity = '',
    this.scopes = const {'reports', 'staff', 'venues', 'catalog'},
  });
  final DemoSession session;
  final String role;
  final String identity;
  final Set<String> scopes;
  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(
    BuildContext,
    Map<String, dynamic>?,
    bool,
    String?,
    Future<void> Function(),
  )
  builder;
  @override
  State<ApiSnapshot> createState() => _ApiSnapshotState();
}

class _ApiSnapshotState extends State<ApiSnapshot> with WidgetsBindingObserver {
  Map<String, dynamic>? data;
  bool busy = false, active = true, authorized = false;
  String? error, actor;
  int? epoch;
  int generation = 0;
  Timer? timer;
  LiveRefreshBinding? live;
  bool get allowed =>
      widget.session.user != null &&
      widget.session.bookingSync?.user?.role == widget.role;
  bool get visible => active && ModalRoute.of(context)?.isCurrent != false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    connect();
  }

  void connect() {
    authorized = allowed;
    actor = widget.session.bookingSync?.user?.id;
    epoch = widget.session.bookingSync?.sessionEpoch;
    widget.session.addListener(changed);
    live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && visible && allowed,
      refresh: reload,
      isBusy: () => busy,
      scopes: widget.scopes,
    );
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && visible && allowed && live?.allowSafetyPoll != false) {
        unawaited(reload());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(reload());
    });
  }

  void disconnect() {
    widget.session.removeListener(changed);
    live?.dispose();
    timer?.cancel();
  }

  void changed() {
    final sync = widget.session.bookingSync;
    if (actor != sync?.user?.id ||
        epoch != sync?.sessionEpoch ||
        authorized != allowed ||
        !allowed) {
      authorized = allowed;
      generation++;
      actor = sync?.user?.id;
      epoch = sync?.sessionEpoch;
      if (mounted) {
        setState(() {
          data = null;
          error = null;
          busy = false;
        });
      }
      if (allowed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(reload());
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant ApiSnapshot old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session) {
      old.session.removeListener(changed);
      live?.dispose();
      timer?.cancel();
      generation++;
      data = null;
      error = null;
      busy = false;
      connect();
    } else if (old.identity != widget.identity || old.role != widget.role) {
      authorized = allowed;
      generation++;
      data = null;
      error = null;
      busy = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(reload());
      });
    }
  }

  Future<void> reload() async {
    if (!mounted || !allowed || busy || !visible) return;
    final request = ++generation, id = actor, version = epoch;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.load();
      if (mounted &&
          request == generation &&
          allowed &&
          actor == id &&
          epoch == version) {
        setState(() => data = result);
      }
    } catch (e) {
      if (mounted && request == generation) {
        if (e is OnlineFailure && e.status == 401) {
          widget.session.bookingSync?.clear();
        }
        if (mounted && request == generation) {
          setState(() {
            data = null;
            error = e is OnlineFailure
                ? e.message
                : 'Chưa tải được dữ liệu. Vui lòng thử lại.';
          });
        }
      }
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active) unawaited(reload());
  }

  @override
  void dispose() {
    generation++;
    disconnect();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    allowed ? data : null,
    allowed && busy,
    allowed ? error : 'Vui lòng đăng nhập đúng tài khoản để xem dữ liệu.',
    reload,
  );
}

Widget snapshotStatus(
  bool busy,
  String? error,
  Future<void> Function() reload,
) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    if (busy) const LinearProgressIndicator(),
    if (error != null)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(error, style: const TextStyle(color: Color(0xFFAE352B))),
            TextButton(
              onPressed: busy ? null : reload,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      ),
  ],
);
