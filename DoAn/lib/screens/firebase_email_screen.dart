import '../widgets/design.dart';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../auth/firebase_email_gateway.dart';
import '../online/online_api.dart';
import 'google_profile_dialog.dart';

class FirebaseEmailScreen extends StatefulWidget {
  const FirebaseEmailScreen({
    super.key,
    required this.session,
    this.expectedRole = "customer",
  });
  final DemoSession session;
  final String expectedRole;
  @override
  State<FirebaseEmailScreen> createState() => _EmailState();
}

class _EmailState extends State<FirebaseEmailScreen> {
  final email = TextEditingController(),
      password = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false, register = false, consent = false, hidden = true;
  String? message;
  @override
  void dispose() {
    if (busy) widget.session.cancelGoogleLogin();
    email.dispose();
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit({bool reset = false}) async {
    if (busy) return;
    final address = email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address) ||
        address.length > 160) {
      setState(() => message = 'Nhập địa chỉ email hợp lệ.');
      return;
    }
    if (!reset &&
        (password.text.length < 8 ||
            password.text.length > 128 ||
            register && (password.text != confirmation.text || !consent))) {
      setState(
        () => message = 'Mật khẩu từ 8–128 ký tự, xác nhận trùng khớp và đồng ý điều khoản khi đăng ký.',
      );
      return;
    }
    final sync = widget.session.bookingSync!;
    final epoch = sync.sessionEpoch;
    final gateway = FirebaseEmailGateway(
      address,
      password.text,
      register: register,
    );
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (reset) {
        final config = await sync.api.firebaseConfig();
        if (!mounted || epoch != sync.sessionEpoch) return;
        if (config['enabled'] != true) {
          throw const OnlineFailure(
            'Đăng nhập bằng email chưa sẵn sàng. Vui lòng thử lại sau.',
          );
        }
        await gateway.reset(config['projectId'] as String);
        if (mounted) {
          setState(
            () => message = 'Nếu email đã đăng ký đăng nhập bằng email xác minh, bạn sẽ nhận được thư đặt lại mật khẩu. Hãy kiểm tra cả thư mục Spam.',
          );
        }
      } else {
        final ok = await widget.session.authenticateGoogle(
          gatewayOverride: gateway,
          expectedRole: widget.expectedRole,
          completeProfile: (identity) async =>
              mounted ? completeGoogleProfile(context, identity) : null,
        );
        if (!mounted) return;
        password.clear();
        confirmation.clear();
        if (ok) {
          if (!await widget.session.flush()) {
            throw const OnlineFailure(
              'Chưa lưu được phiên. Hãy đăng nhập lại để tiếp tục.',
            );
          }
          if (mounted) Navigator.pop(context, true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          message = e is OnlineFailure
              ? e.message
              : 'Chưa thực hiện được. Vui lòng thử lại.';
          if (e is OnlineFailure && e.code == 'email_unverified') {
            register = false;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      title: const Text('Đăng nhập bằng email'),
    ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFE3F6EC),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.mark_email_read_outlined,
                  color: AppColors.green,
                  size: 32,
                ),
                const SizedBox(height: 12),
                Text(
                  register ? 'Kết nối cùng SportMatch' : 'Chào mừng trở lại',
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sử dụng email đã xác minh để đăng nhập. Nếu bạn đã liên kết email trong Bảo mật tài khoản, hồ sơ và lịch sử của bạn được giữ nguyên.',
                  style: TextStyle(color: AppColors.muted, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.expectedRole == 'customer')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Đăng ký email mới'),
                      value: register,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => register = v),
                    ),
                  TextField(
                    key: const Key('firebase-email'),
                    controller: email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: _input('Email', Icons.mail_outline),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('firebase-password'),
                    controller: password,
                    enabled: !busy,
                    obscureText: hidden,
                    decoration: _input('Mật khẩu', Icons.lock_outline).copyWith(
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
                  if (register) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: confirmation,
                      enabled: !busy,
                      obscureText: hidden,
                      decoration: _input(
                        'Xác nhận mật khẩu',
                        Icons.lock_outline,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: consent,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => consent = v ?? false),
                      title: const Text(
                        'Tôi đồng ý với điều khoản và chính sách quyền riêng tư',
                      ),
                    ),
                  ],
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        message!,
                        style: const TextStyle(color: AppColors.green),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('firebase-email-submit'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: busy ? null : submit,
                    child: Text(
                      busy
                          ? 'Đang xử lý…'
                          : register
                          ? 'Đăng ký và gửi email xác minh'
                          : 'Đăng nhập',
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => submit(reset: true),
                    child: const Text('Quên mật khẩu?'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
  InputDecoration _input(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: AppColors.green),
    filled: true,
    fillColor: const Color(0xFFF8FBF9),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
  );
}
