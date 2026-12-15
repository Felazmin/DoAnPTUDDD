import 'email_migration_views.dart';
import '../screens/firebase_email_screen.dart';
import 'google_link_views.dart';
import 'media_views.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../widgets/design.dart';
import 'online_api.dart';

String newRecoveryCode() {
  final random = Random.secure();
  final raw = List.generate(
    20,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join().toUpperCase();
  return List.generate(10, (i) => raw.substring(i * 4, i * 4 + 4)).join('-');
}

String? accountPasswordError(String? value) =>
    value == null ||
        value.length < 8 ||
        value.length > 128 ||
        !RegExp(r'[A-Za-z]').hasMatch(value) ||
        !RegExp(r'\d').hasMatch(value)
    ? 'Mật khẩu từ 8–128 ký tự, gồm chữ và số'
    : null;
AppBar accountBar(BuildContext context, String title) => AppBar(
  title: Text(title, maxLines: 2),
  toolbarHeight: MediaQuery.textScalerOf(context).scale(20) > 30 ? 112 : 64,
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
InputDecoration accountField(String label) => InputDecoration(
  label: Text(label, maxLines: 2, softWrap: true),
  floatingLabelBehavior: FloatingLabelBehavior.always,
  contentPadding: const EdgeInsets.symmetric(vertical: 16),
);

Widget accountError(BuildContext context, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 12),
  child: Text(
    value,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  ),
);

class RecoveryCodePage extends StatefulWidget {
  const RecoveryCodePage({
    super.key,
    required this.code,
    this.message = 'Mã này dùng để khôi phục khi quên mật khẩu.',
  });
  final String code, message;
  @override
  State<RecoveryCodePage> createState() => _RecoveryCodePageState();
}

class _RecoveryCodePageState extends State<RecoveryCodePage> {
  bool saved = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: accountBar(context, 'Lưu mã khôi phục'),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.key_outlined, size: 48, color: AppColors.green),
        const SizedBox(height: 16),
        Text(widget.message),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Wrap(
              key: const Key('account-recovery-code'),
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final group in widget.code.split('-'))
                  SelectableText(
                    group,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Text(
          'Cất mã ở nơi an toàn, ngoài ứng dụng. Không chia sẻ mã cho người khác. Mã dùng thành công một lần sẽ được thay bằng mã mới. Bạn cũng có thể tạo mã mới trong Bảo mật tài khoản.',
        ),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.code));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Đã sao chép mã khôi phục.')),
              );
            }
          },
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép mã'),
        ),
        CheckboxListTile(
          key: const Key('account-code-saved'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Tôi đã lưu mã ở nơi an toàn.'),
          value: saved,
          onChanged: (v) => setState(() => saved = v == true),
        ),
        FilledButton(
          key: const Key('account-code-continue'),
          onPressed: saved ? () => Navigator.pop(context, true) : null,
          child: const Text('Tiếp tục'),
        ),
      ],
    ),
  );
}

class OnlineProfileScreen extends StatefulWidget {
  const OnlineProfileScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<OnlineProfileScreen> createState() => _OnlineProfileScreenState();
}

class _OnlineProfileScreenState extends State<OnlineProfileScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      phone = TextEditingController(),
      email = TextEditingController(),
      year = TextEditingController();
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  String revision = '', loginId = '';
  bool busy = true, loaded = false, blocked = false;
  String? error;
  bool get same =>
      actor != null &&
      actor == widget.session.bookingSync!.user?.id &&
      epoch == widget.session.bookingSync!.sessionEpoch;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      load();
    });
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    year.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!same) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.reloadOnlineAccount();
      if (!mounted || !same) return;
      final u = widget.session.bookingSync!.user!;
      name.text = u.name;
      phone.text = u.phone ?? '';
      email.text = u.email ?? '';
      year.text = u.birthYear?.toString() ?? '';
      revision = u.profileRevision;
      loginId = u.identifier;
      loaded = true;
      blocked = false;
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> avatar() async {
    if (busy || !same) return;
    final u = widget.session.bookingSync!.user!;
    final dirty =
        name.text != u.name ||
        phone.text != (u.phone ?? '') ||
        email.text != (u.email ?? '') ||
        year.text != (u.birthYear?.toString() ?? '');
    if (dirty) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Có thay đổi chưa lưu'),
          content: const Text(
            'Mở quản lý ảnh sẽ tải lại hồ sơ và bỏ thay đổi chưa lưu. Bạn muốn tiếp tục?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Ở lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tiếp tục'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true || !same) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerMediaScreen(session: widget.session),
      ),
    );
    if (mounted && same) await load();
  }

  Future<void> save() async {
    if (busy || blocked || !same || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.saveOnlineProfile({
        'revision': revision,
        'name': name.text.trim(),
        'phone': phone.text.trim().isEmpty
            ? null
            : DemoSession.normalize(phone.text),
        'email': email.text.trim().isEmpty
            ? null
            : email.text.trim().toLowerCase(),
        'birthYear': int.tryParse(year.text),
      });
      if (mounted && same) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã lưu hồ sơ trên máy chủ.')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          blocked =
              e is OnlineFailure &&
              (e.uncertain || [401, 403, 404, 409].contains(e.status));
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      if (!same) {
        return Scaffold(
          appBar: accountBar(context, 'Thông tin cá nhân'),
          body: const Center(
            child: Text('Phiên tài khoản đã thay đổi. Vui lòng đăng nhập lại.'),
          ),
        );
      }
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          appBar: accountBar(context, 'Thông tin cá nhân'),
          body: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) accountError(context, error!),
                Center(child: ServerAvatar(session: widget.session, size: 88)),
                TextButton.icon(
                  key: const Key('api-profile-avatar'),
                  onPressed: busy ? null : avatar,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Thay đổi ảnh đại diện'),
                ),
                Text('Tên đăng nhập gốc: $loginId'),
                const Text(
                  'Tên đăng nhập gốc được giữ nguyên. Thông tin liên hệ chưa được xác minh bằng email hoặc SMS.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('api-profile-name'),
                  controller: name,
                  enabled: loaded && !busy && !blocked,
                  maxLength: 100,
                  decoration: accountField('Họ và tên'),
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? 'Nhập ít nhất 2 ký tự'
                      : null,
                ),
                TextFormField(
                  key: const Key('api-profile-phone'),
                  controller: phone,
                  enabled: loaded && !busy && !blocked,
                  keyboardType: TextInputType.phone,
                  decoration: accountField('Số điện thoại liên hệ'),
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ||
                          RegExp(r'^0[35789]\d{8}$')
                              .hasMatch(DemoSession.normalize(v!))
                      ? null
                      : 'Nhập số điện thoại Việt Nam 10 chữ số',
                ),
                TextFormField(
                  key: const Key('api-profile-email'),
                  controller: email,
                  enabled: loaded && !busy && !blocked,
                  maxLength: 160,
                  keyboardType: TextInputType.emailAddress,
                  decoration: accountField('Email liên hệ'),
                  validator: (v) =>
                      (v?.trim().isEmpty ?? true) ||
                          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                              .hasMatch(v!.trim())
                      ? null
                      : 'Nhập email hợp lệ',
                ),
                TextFormField(
                  key: const Key('api-profile-year'),
                  controller: year,
                  enabled: loaded && !busy && !blocked,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: accountField('Năm sinh (không bắt buộc)'),
                  validator: (v) {
                    if (v?.trim().isEmpty ?? true) return null;
                    final y = int.tryParse(v!);
                    return y != null && y >= 1900 && y <= DateTime.now().year
                        ? null
                        : 'Năm sinh từ 1900 đến năm hiện tại';
                  },
                ),
                FilledButton(
                  key: const Key('api-profile-save'),
                  onPressed: busy || !loaded || blocked ? null : save,
                  child: const Text('Lưu hồ sơ'),
                ),
                if (blocked || !loaded)
                  OutlinedButton(
                    onPressed: busy ? null : load,
                    child: const Text('Tải lại hồ sơ'),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class OnlineAccountSecurityScreen extends StatefulWidget {
  const OnlineAccountSecurityScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<OnlineAccountSecurityScreen> createState() =>
      _OnlineAccountSecurityScreenState();
}

class _OnlineAccountSecurityScreenState
    extends State<OnlineAccountSecurityScreen> {
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController(),
      recoveryPassword = TextEditingController();
  final form = GlobalKey<FormState>();
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  bool busy = false, changed = false, uncertain = false, codeCommitted = false;
  String? error, code, pendingRevision;
  bool get same =>
      actor != null &&
      actor == widget.session.bookingSync!.user?.id &&
      epoch == widget.session.bookingSync!.sessionEpoch;
  @override
  void dispose() {
    current.dispose();
    next.dispose();
    confirm.dispose();
    recoveryPassword.dispose();
    super.dispose();
  }

  Future<void> change() async {
    if (busy || !same || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.changeOnlinePassword(current.text, next.text);
      if (mounted) setState(() => changed = true);
      current.clear();
      next.clear();
      confirm.clear();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          if (e is OnlineFailure && e.uncertain) {
            uncertain = true;
            error = 'Chưa nhận được kết quả. Mật khẩu có thể đã đổi; hãy đăng nhập lại bằng mật khẩu mới để kiểm tra.';
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> showCode() async {
    if (code == null) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => RecoveryCodePage(
          code: code!,
          message:
              'Mã mới đã được lưu trên máy chủ. Mã cũ không còn dùng được.',
        ),
      ),
    );
  }

  Future<void> generate() async {
    if (busy || !same) return;
    if (codeCommitted) {
      await showCode();
      return;
    }
    if (recoveryPassword.text.length < 8) {
      setState(() => error = 'Nhập mật khẩu hiện tại để tạo mã.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    code ??= newRecoveryCode();
    pendingRevision ??= widget.session.bookingSync!.user!.profileRevision;
    try {
      await widget.session.setOnlineRecoveryCode(
        recoveryPassword.text,
        code!,
        pendingRevision!,
      );
      codeCommitted = true;
      recoveryPassword.clear();
      if (mounted && same) await showCode();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          if (e is OnlineFailure && !e.uncertain) {
            code = null;
            pendingRevision = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      if (changed || uncertain) {
        return Scaffold(
          appBar: accountBar(context, 'Bảo mật tài khoản'),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                changed
                    ? 'Đã đổi mật khẩu. Các phiên đăng nhập cũ đã hết hiệu lực.'
                    : error!,
              ),
              FilledButton(
                onPressed: () {
                  if (same) widget.session.logout();
                  Navigator.pop(context);
                },
                child: const Text('Quay lại để đăng nhập'),
              ),
            ],
          ),
        );
      }
      if (!same) {
        return Scaffold(
          appBar: accountBar(context, 'Bảo mật tài khoản'),
          body: const Center(child: Text('Vui lòng đăng nhập lại.')),
        );
      }
      final u = widget.session.bookingSync!.user!;
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          appBar: accountBar(context, 'Bảo mật tài khoản'),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null) accountError(context, error!),
              Center(child: ServerAvatar(session: widget.session, size: 72)),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ServerMediaScreen(session: widget.session),
                        ),
                      ),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Ảnh đại diện'),
              ),
              if (!u.employee)
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                OnlineProfileScreen(session: widget.session),
                          ),
                        ),
                  icon: const Icon(Icons.person_outline),
                  label: const Text('Chỉnh sửa thông tin cá nhân'),
                ),
              OutlinedButton.icon(
                key: const Key('logout-all-devices'),
                onPressed: busy
                    ? null
                    : () async {
                        final approved = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('Đăng xuất tất cả thiết bị?'),
                            content: const Text(
                              'Bạn sẽ cần đăng nhập lại trên các thiết bị đang dùng tài khoản này.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('Hủy'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('Đăng xuất tất cả'),
                              ),
                            ],
                          ),
                        );
                        if (approved != true || !mounted || !same) return;
                        setState(() => busy = true);
                        try {
                          await widget.session.bookingSync!.api
                              .logoutAllDevices();
                          if (same) widget.session.logout();
                        } catch (e) {
                          if (mounted && same) {
                            setState(() => error = e.toString());
                          }
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
                icon: const Icon(Icons.devices),
                label: const Text('Đăng xuất tất cả thiết bị'),
              ),
              GoogleLinkEntry(session: widget.session),
              EmailMigrationEntry(session: widget.session),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FirebaseEmailScreen(
                      session: widget.session,
                      expectedRole: widget.session.bookingSync!.user!.role,
                    ),
                  ),
                ),
                child: const Text('Đăng nhập / đặt lại mật khẩu Firebase'),
              ),
              const Text(
                'Đổi mật khẩu và mã khôi phục bên dưới chỉ áp dụng cho đăng nhập SportMatch cũ. Mật khẩu Firebase được đặt lại qua email.',
              ),
              const SizedBox(height: 16),
              const Text(
                'Đổi mật khẩu SportMatch cũ',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('api-password-current'),
                      controller: current,
                      enabled: !busy && u.hasLocalPassword,
                      obscureText: true,
                      decoration: accountField('Mật khẩu hiện tại'),
                      validator: (v) => (v?.length ?? 0) < 8
                          ? 'Nhập mật khẩu hiện tại'
                          : null,
                    ),
                    TextFormField(
                      key: const Key('api-password-new'),
                      controller: next,
                      enabled: !busy && u.hasLocalPassword,
                      obscureText: true,
                      decoration: accountField('Mật khẩu mới'),
                      validator: (v) =>
                          accountPasswordError(v) ??
                          (v == current.text
                              ? 'Mật khẩu mới phải khác mật khẩu cũ'
                              : null),
                    ),
                    TextFormField(
                      key: const Key('api-password-confirm'),
                      controller: confirm,
                      enabled: !busy && u.hasLocalPassword,
                      obscureText: true,
                      decoration: accountField('Nhập lại mật khẩu mới'),
                      validator: (v) =>
                          v != next.text ? 'Mật khẩu xác nhận chưa khớp' : null,
                    ),
                    const Text(
                      'Sau khi đổi, bạn cần đăng nhập lại trên các thiết bị. Lịch đặt và quyền tài khoản được giữ nguyên.',
                    ),
                    FilledButton(
                      key: const Key('api-password-save'),
                      onPressed: busy || !u.hasLocalPassword ? null : change,
                      child: const Text('Đổi mật khẩu SportMatch cũ'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 32),
              Text(
                u.recoveryConfigured
                    ? 'Mã khôi phục đã được thiết lập'
                    : 'Bạn chưa có mã khôi phục',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'Dùng mã khi quên mật khẩu. Tạo mã mới sẽ làm mã trước đó mất hiệu lực. Không có chức năng xem lại mã cũ.',
              ),
              TextField(
                key: const Key('api-code-password'),
                controller: recoveryPassword,
                enabled: !busy && u.hasLocalPassword && code == null,
                obscureText: true,
                decoration: accountField('Mật khẩu hiện tại để tạo mã'),
              ),
              OutlinedButton.icon(
                key: const Key('api-code-generate'),
                onPressed: busy || !u.hasLocalPassword ? null : generate,
                icon: const Icon(Icons.key_outlined),
                label: Text(
                  codeCommitted ? 'Xem mã vừa tạo' : 'Tạo mã khôi phục mới',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class OnlineRecoveryScreen extends StatefulWidget {
  const OnlineRecoveryScreen({
    super.key,
    required this.session,
    this.identifier = '',
  });
  final DemoSession session;
  final String identifier;
  @override
  State<OnlineRecoveryScreen> createState() => _OnlineRecoveryScreenState();
}

class _OnlineRecoveryScreenState extends State<OnlineRecoveryScreen> {
  final form = GlobalKey<FormState>();
  late final id = TextEditingController(text: widget.identifier);
  final code = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController();
  late final epoch = widget.session.bookingSync!.sessionEpoch;
  Map<String, Object?>? pending;
  String? error, newCode;
  bool busy = false, committed = false, blocked = false;
  bool get same => epoch == widget.session.bookingSync!.sessionEpoch;
  @override
  void dispose() {
    id.dispose();
    code.dispose();
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> reset() async {
    if (busy || blocked || !same || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    newCode ??= newRecoveryCode();
    pending ??= {
      'requestId': const Uuid().v4(),
      'identifier': id.text.trim(),
      'recoveryCode': code.text.trim(),
      'newPassword': password.text,
      'newRecoveryCode': newCode,
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!committed) {
        await widget.session.bookingSync!.api.resetAccountPassword(pending!);
        committed = true;
      }
      if (!mounted || !same) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => RecoveryCodePage(
            code: newCode!,
            message: 'Đã đặt lại mật khẩu. Hãy lưu mã khôi phục mới; mã vừa sử dụng đã hết hiệu lực.',
          ),
        ),
      );
      if (mounted && same && saved == true) {
        widget.session.logout();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Đã khôi phục mật khẩu. Hãy đăng nhập bằng mật khẩu mới.',
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            newCode = null;
          }
          blocked =
              e is OnlineFailure && [401, 403, 404, 409].contains(e.status);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = busy || pending != null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: accountBar(context, 'Khôi phục mật khẩu'),
        body: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Nhập mã khôi phục bạn đã lưu khi đăng ký hoặc tạo trong Bảo mật tài khoản. Đây không phải mã gửi qua SMS/email.',
              ),
              if (!same)
                accountError(
                  context,
                  'Phiên tài khoản đã thay đổi. Vui lòng mở lại màn hình.',
                ),
              if (error != null) accountError(context, error!),
              TextFormField(
                key: const Key('api-reset-identifier'),
                controller: id,
                enabled: !locked,
                decoration: accountField('Email hoặc số điện thoại đăng nhập'),
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Nhập tài khoản' : null,
              ),
              TextFormField(
                key: const Key('api-reset-code'),
                controller: code,
                enabled: !locked,
                obscureText: true,
                maxLength: 64,
                decoration: accountField('Mã khôi phục riêng'),
                validator: (v) =>
                    RegExp(r'^[a-fA-F0-9]{40}$')
                        .hasMatch((v ?? '').replaceAll(RegExp(r'[-\s]'), ''))
                    ? null
                    : 'Nhập đủ mã khôi phục đã lưu',
              ),
              TextFormField(
                key: const Key('api-reset-password'),
                controller: password,
                enabled: !locked,
                obscureText: true,
                decoration: accountField('Mật khẩu mới'),
                validator: accountPasswordError,
              ),
              TextFormField(
                key: const Key('api-reset-confirm'),
                controller: confirm,
                enabled: !locked,
                obscureText: true,
                decoration: accountField('Nhập lại mật khẩu mới'),
                validator: (v) =>
                    v != password.text ? 'Mật khẩu xác nhận chưa khớp' : null,
              ),
              const Text(
                'Sau khi thành công, các phiên cũ bị vô hiệu hóa và bạn được cấp mã khôi phục mới. Nếu mất cả mật khẩu lẫn mã, hiện chưa có khôi phục tự động qua email.',
              ),
              FilledButton(
                key: const Key('api-reset-save'),
                onPressed: busy || blocked || !same ? null : reset,
                child: Text(
                  busy
                      ? 'Đang xử lý…'
                      : committed
                      ? 'Lưu mã khôi phục mới'
                      : pending != null
                      ? 'Thử lại yêu cầu cũ'
                      : 'Đặt lại mật khẩu',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
