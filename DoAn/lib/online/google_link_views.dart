import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import 'account_views.dart';
import 'online_api.dart';
import 'realtime_sync.dart';

class GoogleLinkEntry extends StatelessWidget {
  const GoogleLinkEntry({super.key, required this.session});
  final DemoSession session;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('google-link-entry'),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GoogleLinkScreen(session: session),
      ),
    ),
    icon: const Icon(Icons.link),
    label: const Text('Liên kết Google'),
  );
}

class GoogleLinkScreen extends StatefulWidget {
  const GoogleLinkScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<GoogleLinkScreen> createState() => _GoogleLinkState();
}

class _GoogleLinkState extends State<GoogleLinkScreen>
    with WidgetsBindingObserver {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  final password = TextEditingController();
  Map<String, dynamic>? status;
  Map<String, Object?>? pending;
  String? error;
  bool busy = false, hidden = true;
  LiveRefreshBinding? live;
  bool get current =>
      mounted &&
      actor != null &&
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch;
  void guard() {
    if (!current) {
      throw const OnlineFailure(
        'Phiên tài khoản đã thay đổi. Vui lòng mở lại màn hình.',
      );
    }
  }

  @override
  void initState() {
    super.initState();
    sync.addListener(accountChanged);
    WidgetsBinding.instance.addObserver(this);
    live = LiveRefreshBinding(
      sync.realtime,
      active: () => current && ModalRoute.of(context)?.isCurrent == true,
      isBusy: () => busy,
      scopes: const {'identity'},
      refresh: load,
    );
    unawaited(load());
  }

  void accountChanged() {
    if (!current) {
      pending = null;
      password.clear();
      status = null;
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) {
      unawaited(load());
    }
  }

  Future<void> load() async {
    if (!current || busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final data = await sync.api.googleLinkStatus();
      if (current) {
        setState(() {
          status = data;
          error = null;
          if (data["linked"] == true) pending = null;
        });
      }
    } catch (e) {
      handle(e);
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  void handle(Object e) {
    if (!current) {
      return;
    }
    if (e is OnlineFailure &&
        (e.code == 'session_expired' || e.status == 401 && e.code == null)) {
      widget.session.logout();
      return;
    }
    if (e is OnlineFailure && e.uncertain && pending != null) {
      setState(
        () => error = 'Chưa nhận được kết quả liên kết. Hãy thử lại yêu cầu hoặc tải lại trạng thái.',
      );
    } else {
      pending = null;
      setState(
        () => error = e is OnlineFailure
            ? e.message
            : 'Chưa liên kết được Google. Vui lòng thử lại.',
      );
    }
  }

  Future<void> submit() async {
    final payload = pending;
    if (payload == null) {
      return;
    }
    guard();
    final result = await sync.api.linkGoogle(payload);
    guard();
    setState(() {
      status = result;
      pending = null;
      error = null;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã liên kết Google với tài khoản hiện tại.'),
      ),
    );
  }

  Future<void> begin() async {
    if (busy || pending != null || !current) {
      return;
    }
    if (password.text.length < 8 || password.text.length > 128) {
      setState(
        () => error = 'Nhập mật khẩu hiện tại của tài khoản SportMatch.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.withGoogleLinkAction((gateway) async {
        guard();
        final proof = await sync.api.authorizeGoogleLink(password.text);
        guard();
        password.clear();
        final google = await gateway.signIn(proof['projectId'] as String);
        guard();
        if (google == null) {
          return;
        }
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Xác nhận liên kết Google'),
            content: SingleChildScrollView(
              child: Text(
                'Liên kết ${google.email} với tài khoản ${sync.user!.name} (${sync.user!.identifier})? Hồ sơ, quyền và lịch sử hiện tại được giữ nguyên.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const Key('google-link-confirm'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Đồng ý liên kết'),
              ),
            ],
          ),
        );
        guard();
        if (confirmed != true) {
          return;
        }
        pending = Map<String, Object?>.unmodifiable({
          'requestId': const Uuid().v4(),
          'authorization': proof['authorization'],
          'idToken': google.token,
        });
        await submit();
      });
    } catch (e) {
      handle(e);
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> retry() async {
    if (busy || pending == null || !current) {
      return;
    }
    setState(() => busy = true);
    try {
      final fresh = await sync.api.googleLinkStatus();
      guard();
      if (fresh['linked'] == true) {
        setState(() {
          status = fresh;
          pending = null;
          error = null;
        });
      } else {
        await submit();
      }
    } catch (e) {
      handle(e);
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  void dispose() {
    sync.removeListener(accountChanged);
    WidgetsBinding.instance.removeObserver(this);
    live?.dispose();
    password.dispose();
    pending = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: accountBar(context, 'Liên kết Google'),
    body: !current
        ? const Center(child: Text('Vui lòng đăng nhập lại.'))
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (busy) const LinearProgressIndicator(),
              Text(
                sync.user!.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              Text(sync.user!.identifier),
              const SizedBox(height: 16),
              const Text(
                'Dùng Google để đăng nhập vào chính tài khoản SportMatch này, giữ nguyên hồ sơ, quyền và lịch sử.',
              ),
              if (error != null) accountError(context, error!),
              if (status?['linked'] == true) ...[
                const SizedBox(height: 16),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.verified_user_outlined),
                  title: Text('Đã liên kết Google'),
                ),
                if (status?['email'] is String)
                  SelectableText(status!['email'] as String),
                const Text(
                  'Bạn có thể dùng Google tại màn hình đăng nhập đúng vai trò của mình.',
                ),
              ] else if (status != null) ...[
                if (status?['enabled'] != true)
                  const Text(
                    'Liên kết Google hiện chưa được cấu hình trên máy chủ.',
                  ),
                if (!widget.session.googleAvailable)
                  const Text(
                    'Việc chọn tài khoản Google hiện hỗ trợ trên ứng dụng Android.',
                  ),
                if (status?['hasLocalPassword'] == false)
                  const Text(
                    'Cần xác thực tài khoản hiện có trước khi thêm phương thức đăng nhập.',
                  ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('google-link-password'),
                  controller: password,
                  enabled: !busy && pending == null,
                  obscureText: hidden,
                  maxLength: 128,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu SportMatch hiện tại',
                    suffixIcon: IconButton(
                      tooltip: hidden ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                      onPressed: busy
                          ? null
                          : () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                FilledButton(
                  key: const Key('google-link-start'),
                  onPressed:
                      busy ||
                          pending != null ||
                          status?['canLink'] != true ||
                          !widget.session.googleAvailable
                      ? null
                      : begin,
                  child: const Text('Tiếp tục với Google'),
                ),
              ],
              if (pending != null)
                OutlinedButton(
                  key: const Key('google-link-retry'),
                  onPressed: busy ? null : retry,
                  child: const Text('Thử lại yêu cầu liên kết'),
                ),
              TextButton(
                key: const Key('google-link-refresh'),
                onPressed: busy ? null : load,
                child: const Text('Tải lại trạng thái'),
              ),
            ],
          ),
  );
}
