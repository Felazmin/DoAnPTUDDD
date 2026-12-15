import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../online/communication_views.dart';
import '../online/communication_sync.dart';
import '../online/online_api.dart';

class PushSettingsCard extends StatelessWidget {
  const PushSettingsCard({super.key, required this.session});
  final DemoSession session;
  @override
  Widget build(BuildContext context) {
    final push = session.push;
    if (push == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: push,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Thông báo đẩy',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'Nhận cập nhật khi ứng dụng không mở. Nội dung chi tiết chỉ hiển thị sau khi đăng nhập.',
              ),
              if (push.busy) const LinearProgressIndicator(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Nhận trên các thiết bị đã đăng ký'),
                value: push.enabled,
                onChanged:
                    !push.authenticated ||
                        push.busy ||
                        push.uncertain ||
                        (!push.enabled && !push.ready)
                    ? null
                    : push.setEnabled,
              ),
              Text(
                !push.gateway.supported
                    ? 'Thiết bị này chưa hỗ trợ thông báo đẩy.'
                    : !push.ready
                    ? 'Thông báo đẩy chưa được cấu hình cho ứng dụng.'
                    : !push.allowedPermission
                    ? 'Chưa cấp quyền thông báo trên thiết bị.'
                    : push.registered
                    ? 'Thiết bị đã đăng ký nhận thông báo.'
                    : 'Thiết bị chưa đăng ký nhận thông báo.',
              ),
              if (push.error != null) Text(push.error!),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: push.busy ? null : push.refresh,
                    child: const Text('Tải lại trạng thái'),
                  ),
                  if (push.uncertain)
                    TextButton(
                      onPressed: push.busy ? null : push.retry,
                      child: const Text('Thử lại yêu cầu'),
                    ),
                  if (push.enabled && push.ready && !push.registered)
                    TextButton(
                      onPressed: push.busy ? null : () => push.setEnabled(true),
                      child: const Text('Đăng ký thiết bị này'),
                    ),
                  TextButton(
                    onPressed: push.busy || !push.registered || !push.enabled
                        ? null
                        : push.test,
                    child: const Text('Kiểm tra nhận thông báo'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServerPushNoticeScreen extends StatefulWidget {
  const ServerPushNoticeScreen({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<ServerPushNoticeScreen> createState() => _ServerPushNoticeState();
}

class _ServerPushNoticeState extends State<ServerPushNoticeScreen> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  Map<String, dynamic>? notice;
  bool busy = true;
  String? error;
  bool get allowed =>
      mounted &&
      actor != null &&
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch;
  @override
  void initState() {
    super.initState();
    sync.addListener(changed);
    unawaited(load());
  }

  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    try {
      final row = await sync.api.pushRequest('GET', 'notices/${widget.id}');
      if (!allowed) return;
      await sync.api.communication('POST', 'notices/${widget.id}/read', {
        'requestId': communicationId(),
        'read': true,
      });
      if (allowed) setState(() => notice = row);
    } catch (_) {
      if (allowed) {
        setState(
          () => error = 'Thông báo không còn khả dụng hoặc tài khoản này không có quyền xem.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    sync.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chi tiết thông báo')),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: !allowed
          ? const Text('Vui lòng đăng nhập lại để xem thông báo.')
          : ListView(
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                if (notice != null) ...[
                  Text(
                    '${notice!['title']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  Text('${notice!['body']}'),
                  Text(communicationDate(notice!['createdAt'])),
                  const SizedBox(height: 16),
                  if (noticeDestination(widget.session, notice!) != null)
                    FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              noticeDestination(widget.session, notice!)!,
                        ),
                      ),
                      child: const Text('Xem nội dung liên quan'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ServerNoticeInboxScreen(session: widget.session),
                      ),
                    ),
                    child: const Text('Mở hộp thư thông báo'),
                  ),
                ],
              ],
            ),
    ),
  );
}
