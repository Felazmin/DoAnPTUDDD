import '../auth/google_login_gateway.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../auth/firebase_email_gateway.dart';
import 'account_views.dart';
import 'online_api.dart';
import 'realtime_sync.dart';

class EmailMigrationEntry extends StatelessWidget {
  const EmailMigrationEntry({super.key, required this.session});
  final DemoSession session;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const Key('email-migration-entry'),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => EmailMigrationScreen(session: session),
      ),
    ),
    icon: const Icon(Icons.link),
    label: const Text('Chuyển sang Email Firebase'),
  );
}

class EmailMigrationScreen extends StatefulWidget {
  const EmailMigrationScreen({super.key, required this.session, this.gateway});
  final DemoSession session;
  final GoogleLoginGateway? gateway;
  @override
  State<EmailMigrationScreen> createState() => _EmailMigrationState();
}

class _EmailMigrationState extends State<EmailMigrationScreen>
    with WidgetsBindingObserver {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  final password = TextEditingController();
  late final email = TextEditingController(text: sync.user?.email ?? '');
  final firebasePassword = TextEditingController(),
      confirmation = TextEditingController();
  bool create = false, attachGoogle = true;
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
      firebasePassword.clear();
      confirmation.clear();
      email.clear();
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
      final data = await sync.api.googleLinkStatus(email: true);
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
        content: Text('Đã liên kết Email Firebase với tài khoản hiện tại.'),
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
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim()) ||
        email.text.trim().length > 160 ||
        firebasePassword.text.length < 8 ||
        firebasePassword.text.length > 128 ||
        create && firebasePassword.text != confirmation.text) {
      setState(
        () => error = 'Nhập email hợp lệ, mật khẩu Firebase từ 8–128 ký tự và xác nhận trùng khớp khi tạo mới.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.withGoogleLinkAction(
        (gateway) async {
          guard();
          final proof = await sync.api.authorizeGoogleLink(
            password.text,
            email: true,
          );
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
              title: const Text('Xác nhận liên kết Email Firebase'),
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
                  key: const Key('email-migration-confirm'),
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
            'provider': 'password',
          });
          await submit();
        },
        gatewayOverride:
            widget.gateway ??
            FirebaseEmailGateway(
              email.text.trim(),
              firebasePassword.text,
              register: create,
              linkGoogle: status?["googleLinked"] == true && attachGoogle
                  ? widget.session.googleLogin
                  : null,
              isCurrent: () => current,
            ),
      );
    } catch (e) {
      handle(e);
      if (mounted && e is OnlineFailure && e.code == 'email_unverified') {
        setState(() => create = false);
      }
    } finally {
      if (mounted) {
        firebasePassword.clear();
        confirmation.clear();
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
      final fresh = await sync.api.googleLinkStatus(email: true);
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
    email.dispose();
    firebasePassword.dispose();
    confirmation.dispose();
    pending = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: accountBar(context, 'Chuyển sang Email Firebase'),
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
                'Xác minh tài khoản cũ rồi liên kết Email/Password Firebase. Giữ nguyên hồ sơ, quyền và lịch sử. Mật khẩu SportMatch cũ và mật khẩu Firebase được quản lý riêng. Nếu email mới, tạo và xác minh thư trước; sau đó nhập lại mật khẩu SportMatch để hoàn tất. Google đã liên kết phải giữ cùng UID, không được thay bằng danh tính khác.',
              ),
              if (error != null) accountError(context, error!),
              if (status?['linked'] == true) ...[
                const SizedBox(height: 16),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.verified_user_outlined),
                  title: Text('Đã liên kết Email Firebase'),
                ),
                if (status?['email'] is String)
                  SelectableText(status!['email'] as String),
                const Text(
                  'Bạn có thể dùng Email Firebase tại màn hình đăng nhập đúng vai trò của mình.',
                ),
              ] else if (status != null) ...[
                if (status?['enabled'] != true)
                  const Text(
                    'Chuyển sang Email Firebase hiện chưa được cấu hình trên máy chủ.',
                  ),
                if (!widget.session.googleAvailable)
                  const Text(
                    'Việc chọn email Firebase hiện hỗ trợ trên ứng dụng Android.',
                  ),
                if (status?['hasLocalPassword'] == false)
                  const Text(
                    'Cần xác thực tài khoản hiện có trước khi thêm phương thức đăng nhập.',
                  ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('email-migration-password'),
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
                if (status?['googleLinked'] == true)
                  SwitchListTile(
                    value: attachGoogle,
                    onChanged: busy || pending != null
                        ? null
                        : (v) => setState(() => attachGoogle = v),
                    title: const Text(
                      'Xác thực Google đã liên kết để thêm mật khẩu cùng tài khoản',
                    ),
                  ),
                TextField(
                  controller: email,
                  enabled: !busy && pending == null,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Firebase',
                  ),
                ),
                TextField(
                  controller: firebasePassword,
                  enabled: !busy && pending == null,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Mật khẩu Firebase (riêng với mật khẩu cũ)',
                  ),
                ),
                SwitchListTile(
                  value: create,
                  onChanged: busy || pending != null
                      ? null
                      : (v) => setState(() => create = v),
                  title: const Text(
                    'Tạo email Firebase mới và gửi thư xác minh',
                  ),
                ),
                if (create)
                  TextField(
                    controller: confirmation,
                    enabled: !busy && pending == null,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Xác nhận mật khẩu Firebase',
                    ),
                  ),
                FilledButton(
                  key: const Key('email-migration-start'),
                  onPressed:
                      busy ||
                          pending != null ||
                          status?['canLink'] != true ||
                          !widget.session.googleAvailable
                      ? null
                      : begin,
                  child: const Text('Xác thực Email Firebase'),
                ),
              ],
              if (pending != null)
                OutlinedButton(
                  key: const Key('email-migration-retry'),
                  onPressed: busy ? null : retry,
                  child: const Text('Thử lại yêu cầu liên kết'),
                ),
              TextButton(
                key: const Key('email-migration-refresh'),
                onPressed: busy ? null : load,
                child: const Text('Tải lại trạng thái'),
              ),
            ],
          ),
  );
}
