import 'package:flutter/material.dart';

import '../auth/google_login_gateway.dart';

Future<GoogleProfileInput?> completeGoogleProfile(
  BuildContext context,
  GoogleLoginIdentity identity,
) => showDialog<GoogleProfileInput>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _GoogleProfileDialog(identity: identity),
);

class _GoogleProfileDialog extends StatefulWidget {
  const _GoogleProfileDialog({required this.identity});
  final GoogleLoginIdentity identity;
  @override
  State<_GoogleProfileDialog> createState() => _GoogleProfileState();
}

class _GoogleProfileState extends State<_GoogleProfileDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.identity.name);
  final phone = TextEditingController();
  bool consent = false;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Hoàn thiện tài khoản'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.identity.email),
            const SizedBox(height: 12),
            const Text('Bổ sung thông tin liên hệ để sử dụng SportMatch.'),
            const SizedBox(height: 12),
            TextFormField(
              controller: name,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Họ và tên'),
              validator: (v) =>
                  v == null ||
                      v.trim().length < 2 ||
                      v.trim().length > 100 ||
                      v.contains(RegExp(r'[\x00-\x1F\x7F]'))
                  ? 'Nhập họ tên từ 2–100 ký tự'
                  : null,
            ),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại liên hệ',
              ),
              validator: (v) =>
                  RegExp(r'^0[35789]\d{8}$')
                      .hasMatch((v ?? '').replaceAll(RegExp(r'[\s()-]'), ''))
                  ? null
                  : 'Nhập số điện thoại Việt Nam hợp lệ',
            ),
            const Text(
              'Số điện thoại này dùng để liên hệ đặt sân; chưa được xác minh bằng OTP.',
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: consent,
              onChanged: (v) => setState(() => consent = v ?? false),
              title: const Text(
                'Tôi đồng ý với điều khoản sử dụng và chính sách quyền riêng tư của SportMatch.',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: consent
            ? () {
                if (form.currentState!.validate()) {
                  Navigator.pop(
                    context,
                    GoogleProfileInput(
                      name: name.text.trim(),
                      phone: phone.text.replaceAll(RegExp(r'[\s()-]'), ''),
                      consent: true,
                    ),
                  );
                }
              }
            : null,
        child: const Text('Tiếp tục'),
      ),
    ],
  );
}
