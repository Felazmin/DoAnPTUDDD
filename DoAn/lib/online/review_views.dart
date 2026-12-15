import 'admin_directory_cards.dart';
import 'realtime_sync.dart';
import '../widgets/design.dart';
import '../booking/demo_booking.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import 'online_api.dart';
import 'media_views.dart';
import 'synced_booking_views.dart';

String reviewStateLabel(String value) =>
    const {
      'draft': 'Bản nháp',
      'pending': 'Chờ duyệt',
      'approved': 'Đã duyệt',
      'supplement': 'Cần bổ sung',
      'rejected': 'Từ chối',
      'withdrawn': 'Đã rút',
    }[value] ??
    value;
AppBar _bar(String title) => AppBar(
  title: Text(title),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
String _stamp(Object? raw) {
  final d = DateTime.tryParse('$raw')?.toUtc().add(const Duration(hours: 7));
  return d == null
      ? ''
      : '${bookingDate(d)} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String _decisionLabel(String s) => s == 'approved'
    ? 'Phê duyệt'
    : s == 'supplement'
    ? 'Yêu cầu bổ sung'
    : 'Từ chối';
String _error(Object e) => e is OnlineFailure
    ? e.message
    : 'Không kết nối được máy chủ. Vui lòng thử lại.';
Widget _card(List<Widget> children) => Card(
  color: Colors.white,
  margin: const EdgeInsets.only(bottom: 12),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

class ServerOwnerReviewDirectory extends StatelessWidget {
  const ServerOwnerReviewDirectory({super.key, required this.session});
  final DemoSession session;
  @override
  Widget build(BuildContext context) {
    final sync = session.bookingSync!;
    return BookingSyncBoundary(
      sync: sync,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => Scaffold(
          appBar: _bar('Hồ sơ cơ sở'),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              BookingSyncStatus(sync: sync),
              if (sync.user?.owner != true)
                const Text('Vui lòng đăng nhập chủ sân.')
              else ...[
                const Text(
                  'Chọn cơ sở để gửi hồ sơ, xem tiến trình hoặc bổ sung giấy tờ.',
                ),
                for (final v in sync.managedVenues)
                  _card([
                    Text(
                      v.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(reviewStateLabel(v.reviewState)),
                    if (v.reviewNote.isNotEmpty) Text(v.reviewNote),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ServerSubmissionScreen(
                            session: session,
                            venueId: v.id,
                          ),
                        ),
                      ),
                      child: const Text('Xem hồ sơ'),
                    ),
                  ]),
                if (sync.managedVenues.isEmpty)
                  const Text(
                    'Chưa có cơ sở trên máy chủ. Thêm cơ sở trong Sân của tôi.',
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ServerSubmissionScreen extends StatefulWidget {
  const ServerSubmissionScreen({
    super.key,
    required this.session,
    required this.venueId,
  });
  final DemoSession session;
  final String venueId;
  @override
  State<ServerSubmissionScreen> createState() => _ServerSubmissionScreenState();
}

class _ServerSubmissionScreenState extends State<ServerSubmissionScreen> {
  LiveRefreshBinding? _live;
  final representative = TextEditingController(),
      note = TextEditingController();
  final form = GlobalKey<FormState>();
  late final sync = widget.session.bookingSync!;
  late final actor = sync.user?.id, epoch = sync.sessionEpoch;
  bool get same =>
      actor != null && actor == sync.user?.id && epoch == sync.sessionEpoch;
  List<Map<String, dynamic>> rows = [];
  String? error;
  bool busy = false, consent = false;
  Map<String, Object?>? pending;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'venues'},
    );
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (!busy && pending == null) unawaited(load(silent: true));
    });
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    representative.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> load({bool silent = false}) async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final next = await sync.api.submissions(widget.venueId);
      await sync.refresh(null, widget.venueId);
      if (mounted && same) {
        setState(() {
          rows = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && same) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    if (!same || busy) return;
    final v = sync.managedVenues
        .where((v) => v.id == widget.venueId)
        .firstOrNull;
    if (v == null) return;
    if (pending == null) {
      if (!form.currentState!.validate()) return;
      if (!consent) {
        setState(() => error = 'Cần xác nhận thông tin hồ sơ.');
        return;
      }
      pending = {
        'requestId': const Uuid().v4(),
        'revision': v.revision,
        'representative': representative.text.trim(),
        'note': note.text.trim(),
        'consent': true,
      };
    }
    setState(() => busy = true);
    try {
      await sync.api.submitVenue(v.id, pending!);
      if (!same) return;
      pending = null;
      await sync.refresh(null, v.id);
      final next = await sync.api.submissions(v.id);
      if (mounted && same) {
        setState(() {
          rows = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = _error(e);
          if (e is OnlineFailure && !e.uncertain) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> withdraw(Map<String, dynamic> s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rút hồ sơ để chỉnh sửa?'),
        content: const Text(
          'Bản đã gửi được giữ trong lịch sử. Sau khi sửa, bạn cần gửi hồ sơ mới.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ hồ sơ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Rút hồ sơ'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || !same || busy) return;
    setState(() => busy = true);
    try {
      await sync.api.withdrawVenue(widget.venueId, s);
      if (mounted && same) {
        setState(() => busy = false);
        await load();
      }
    } catch (e) {
      if (mounted && same) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final v = sync.managedVenues
          .where((v) => v.id == widget.venueId)
          .firstOrNull;
      return Scaffold(
        appBar: _bar('Hồ sơ xét duyệt'),
        body: !same
            ? const Center(child: Text('Phiên đăng nhập đã thay đổi.'))
            : RefreshIndicator(
                onRefresh: load,
                child: Form(
                  key: form,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Text(error!, key: const Key('submission-error')),
                      if (v != null) ...[
                        _card([
                          Text(
                            v.name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Trạng thái: ${reviewStateLabel(v.reviewState)}',
                          ),
                          Text(
                            v.hasPublished
                                ? 'Bản đã duyệt vẫn được giữ trong thời gian xét sửa đổi.'
                                : 'Chưa công bố, chưa nhận đặt sân.',
                          ),
                          if (v.adminSuspended)
                            const Text('Admin đã tạm khóa cơ sở.'),
                          if (v.reviewNote.isNotEmpty)
                            Text('Phản hồi: ${v.reviewNote}'),
                          if (v.draft != null)
                            Text(
                              'Bản đề xuất: ${v.draft!['name']} · ${v.draft!['address']}',
                            ),
                        ]),
                        OutlinedButton.icon(
                          onPressed: busy || pending != null
                              ? null
                              : () =>
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => ServerMediaScreen(
                                          session: widget.session,
                                          venueId: v.id,
                                        ),
                                      ),
                                    ).then((_) {
                                      if (mounted) unawaited(load());
                                    }),
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Ảnh sân & giấy tờ pháp lý'),
                        ),
                        if (v.reviewState != 'pending')
                          _card([
                            const Text(
                              'Cần có ít nhất 1 sân con đang mở, 1 ảnh sân và 1 giấy tờ pháp lý. Admin sẽ kiểm tra hồ sơ trước khi công bố.',
                            ),
                            TextFormField(
                              key: const Key('submission-representative'),
                              controller: representative,
                              enabled: !busy && pending == null,
                              maxLength: 100,
                              decoration: const InputDecoration(
                                labelText: 'Người đại diện *',
                              ),
                              validator: (s) => (s?.trim().length ?? 0) < 2
                                  ? 'Nhập tên người đại diện'
                                  : null,
                            ),
                            TextFormField(
                              controller: note,
                              enabled: !busy && pending == null,
                              maxLength: 300,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Ghi chú gửi admin',
                              ),
                            ),
                            CheckboxListTile(
                              value: consent,
                              onChanged: busy || pending != null
                                  ? null
                                  : (v) => setState(() => consent = v ?? false),
                              title: const Text(
                                'Tôi xác nhận thông tin và giấy tờ gửi kèm là chính xác.',
                              ),
                            ),
                            FilledButton(
                              key: const Key('submission-send'),
                              onPressed: busy ? null : send,
                              child: Text(
                                pending == null
                                    ? 'Gửi hồ sơ xét duyệt'
                                    : 'Thử lại yêu cầu đã gửi',
                              ),
                            ),
                            if (pending != null)
                              const Text(
                                'Chưa xác định kết quả. Giữ nguyên nội dung khi thử lại hoặc tải lại để kiểm tra hồ sơ.',
                              ),
                          ]),
                      ],
                      const SizedBox(height: 12),
                      const Text(
                        'Lịch sử hồ sơ (20 lần gần nhất)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      for (final s in rows)
                        _card([
                          Text(
                            '${reviewStateLabel(s['state'] as String)} · ${_stamp(s['submittedAt'])}',
                          ),
                          Text('Đại diện: ${s['representative']}'),
                          Text(
                            '${(s['profile'] as Map)['name']} · ${(s['profile'] as Map)['address']}',
                          ),
                          if ((s['reviewNote'] as String).isNotEmpty)
                            Text('Phản hồi: ${s['reviewNote']}'),
                          for (final f
                              in (s['files'] as List)
                                  .cast<Map<String, dynamic>>())
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ServerFileViewer(
                                    session: widget.session,
                                    file: OnlineMedia.fromJson(f),
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.attach_file),
                              label: Text(f['fileName'] as String),
                            ),
                          if (s['state'] == 'pending')
                            OutlinedButton(
                              onPressed: busy ? null : () => withdraw(s),
                              child: const Text('Rút hồ sơ để chỉnh sửa'),
                            ),
                        ]),
                      if (rows.isEmpty && !busy) const Text('Chưa gửi hồ sơ.'),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

class ServerAdminReviewScreen extends StatefulWidget {
  const ServerAdminReviewScreen({
    super.key,
    required this.session,
    this.embedded = false,
  });
  final DemoSession session;
  final bool embedded;
  @override
  State<ServerAdminReviewScreen> createState() =>
      _ServerAdminReviewScreenState();
}

class _ServerAdminReviewScreenState extends State<ServerAdminReviewScreen> {
  LiveRefreshBinding? _live;
  String state = 'pending';
  int page = 1, total = 0;
  List<Map<String, dynamic>> items = [];
  bool busy = false;
  String? error;
  Timer? timer;
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.role == 'admin';
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'venues', 'reports'},
    );
    unawaited(load());
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (!busy) unawaited(load());
    });
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final data = await sync.api.reviewQueue(state, page);
      if (mounted && same) {
        setState(() {
          items = (data['items'] as List).cast<Map<String, dynamic>>();
          total = data['total'] as int;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => !same
          ? const Center(child: Text('Cần đăng nhập admin trên máy chủ.'))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const Text(
                    'Hồ sơ cơ sở trên máy chủ',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  DropdownButton<String>(
                    value: state,
                    isExpanded: true,
                    items: [
                      for (final s in [
                        'pending',
                        'supplement',
                        'rejected',
                        'approved',
                        'withdrawn',
                        'all',
                      ])
                        DropdownMenuItem(
                          value: s,
                          child: Text(
                            s == 'all' ? 'Tất cả' : reviewStateLabel(s),
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (s) {
                            setState(() {
                              state = s!;
                              page = 1;
                            });
                            unawaited(load());
                          },
                  ),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) Text(error!),
                  for (final s in items)
                    _card([
                      Text(
                        (s['profile'] as Map)['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${reviewStateLabel(s['state'] as String)} · ${s['representative']}',
                      ),
                      Text((s['profile'] as Map)['address'] as String),
                      TextButton(
                        onPressed: () =>
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ServerAdminReviewDetail(
                                  session: widget.session,
                                  id: s['id'] as String,
                                ),
                              ),
                            ).then((_) {
                              if (mounted) unawaited(load());
                            }),
                        child: const Text('Kiểm tra hồ sơ'),
                      ),
                    ]),
                  if (items.isEmpty && !busy)
                    const Text('Không có hồ sơ ở trạng thái này.'),
                  _pages(page, total, busy, (p) {
                    page = p;
                    unawaited(load());
                  }),
                ],
              ),
            ),
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: _bar('Trung tâm xử lý'),
            body: SafeArea(child: body),
          );
  }
}

Widget _pages(int page, int total, bool busy, void Function(int) change) => Row(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    IconButton(
      onPressed: busy || page <= 1 ? null : () => change(page - 1),
      icon: const Icon(Icons.chevron_left),
    ),
    Flexible(
      child: Text(
        'Trang $page / ${((total + 19) ~/ 20).clamp(1, 999999)} · $total mục',
      ),
    ),
    IconButton(
      onPressed: busy || page * 20 >= total ? null : () => change(page + 1),
      icon: const Icon(Icons.chevron_right),
    ),
  ],
);

class ServerAdminReviewDetail extends StatefulWidget {
  const ServerAdminReviewDetail({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<ServerAdminReviewDetail> createState() =>
      _ServerAdminReviewDetailState();
}

class _ServerAdminReviewDetailState extends State<ServerAdminReviewDetail> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  Map<String, dynamic>? data;
  Map<String, Object?>? pending;
  String? error;
  bool busy = false;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.role == 'admin';
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final next = await sync.api.reviewDetail(widget.id);
      if (mounted && same) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(String decision) async {
    if (!same || busy || data == null) return;
    if (pending == null) {
      final answer = await _confirm(context, _decisionLabel(decision));
      if (answer == null || !mounted || !same) return;
      pending = {
        'requestId': const Uuid().v4(),
        'revision': data!['revision'],
        'venueRevision': data!['venueRevision'],
        'decision': decision,
        'reason': answer.$1,
        'password': answer.$2,
      };
    }
    setState(() => busy = true);
    try {
      await sync.api.decideReview(widget.id, pending!);
      if (!same) return;
      pending = null;
      final next = await sync.api.reviewDetail(widget.id);
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          if (e is OnlineFailure && !e.uncertain) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => Scaffold(
      appBar: _bar('Kiểm tra hồ sơ'),
      body: !same
          ? const Center(child: Text('Phiên đăng nhập đã thay đổi.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                TextButton(
                  onPressed: busy ? null : load,
                  child: const Text('Tải lại hồ sơ'),
                ),
                if (data != null) ...[
                  _card([
                    Text(
                      '${(data!['profile'] as Map)['name']}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(reviewStateLabel(data!['state'] as String)),
                    Text('Người đại diện: ${data!['representative']}'),
                    Text('Ghi chú: ${data!['note']}'),
                    for (final e in (data!['profile'] as Map).entries)
                      Text(
                        '${const {'address': 'Địa chỉ', 'sport': 'Môn thể thao', 'phone': 'Điện thoại', 'openHour': 'Giờ mở cửa', 'closeHour': 'Giờ đóng cửa', 'name': 'Tên cơ sở'}[e.key] ?? e.key}: ${e.value}',
                      ),
                    if ((data!['reviewNote'] as String).isNotEmpty)
                      Text('Kết quả: ${data!['reviewNote']}'),
                  ]),
                  const Text(
                    'Ảnh và giấy tờ trong lần gửi này',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final f
                      in (data!['files'] as List).cast<Map<String, dynamic>>())
                    _card([
                      Text(
                        f['kind'] == 'legal_document'
                            ? 'Giấy tờ pháp lý'
                            : 'Ảnh sân',
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ServerFileViewer(
                              session: widget.session,
                              file: OnlineMedia.fromJson(f),
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.description_outlined),
                        label: Text(f['fileName'] as String),
                      ),
                    ]),
                  if (data!['state'] == 'pending') ...[
                    if (pending == null)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in [
                            'approved',
                            'supplement',
                            'rejected',
                          ])
                            FilledButton(
                              onPressed: busy ? null : () => decide(s),
                              child: Text(_decisionLabel(s)),
                            ),
                        ],
                      )
                    else
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => decide(pending!['decision'] as String),
                        child: const Text('Thử lại quyết định đã gửi'),
                      ),
                    const Text(
                      'Duyệt sẽ công bố hồ sơ này. Khóa nhận đặt do admin áp dụng vẫn được giữ nguyên.',
                    ),
                  ],
                ],
              ],
            ),
    ),
  );
}

Future<(String, String)?> _confirm(BuildContext context, String title) async {
  final reason = TextEditingController(), password = TextEditingController();
  final form = GlobalKey<FormState>();
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('review-reason'),
                controller: reason,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Lý do / nhận xét *',
                ),
                validator: (s) =>
                    (s?.trim().length ?? 0) < 5 ? 'Nhập ít nhất 5 ký tự' : null,
              ),
              TextFormField(
                key: const Key('review-password'),
                controller: password,
                obscureText: true,
                maxLength: 128,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu admin *',
                ),
                validator: (s) =>
                    (s ?? '').isEmpty ? 'Nhập mật khẩu xác nhận' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('review-confirm'),
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(ctx, (reason.text.trim(), password.text));
            }
          },
          child: const Text('Xác nhận'),
        ),
      ],
    ),
  );
  // Controllers live until the dialog's closing animation has finished.
  Future<void>.delayed(const Duration(milliseconds: 400), () {
    reason.dispose();
    password.dispose();
  });
  return result;
}

class ServerAdminDirectory extends StatefulWidget {
  const ServerAdminDirectory({
    super.key,
    required this.session,
    required this.kind,
    this.onKind,
    this.embedded = false,
  });
  final DemoSession session;
  final int kind;
  final ValueChanged<int>? onKind;
  final bool embedded;
  @override
  State<ServerAdminDirectory> createState() => _ServerAdminDirectoryState();
}

class _ServerAdminDirectoryState extends State<ServerAdminDirectory> {
  late int kind = widget.kind;
  int page = 1, total = 0;
  List<Map<String, dynamic>> items = [];
  String query = '', state = 'all', role = 'all';
  bool hideTestNames = false;
  final search = TextEditingController();
  String? error;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool busy = false;
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.role == 'admin';
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final data = await sync.api.adminDirectory(kind, page);
      if (mounted && same) {
        setState(() {
          items = (data['items'] as List).cast<Map<String, dynamic>>();
          total = data['total'] as int;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = _error(e);
          items = [];
          total = 0;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> status(Map<String, dynamic> row) async {
    final active = kind == 0
        ? row['adminSuspended'] == true
        : row['active'] != true;
    final answer = await _confirm(context, active ? 'Mở khóa' : 'Tạm khóa');
    if (answer == null || !same || busy || !mounted) return;
    setState(() => busy = true);
    try {
      await sync.api.adminStatus(kind, row['id'] as String, {
        'requestId': const Uuid().v4(),
        'revision': row['revision'],
        'active': active,
        'reason': answer.$1,
        'password': answer.$2,
      });
      if (mounted && same) {
        setState(() => busy = false);
        await load();
      }
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = _error(e);
          items = [];
          total = 0;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = filterAdminDirectory(
      items,
      kind: kind,
      query: query,
      state: state,
      role: role,
      hideTestNames: hideTestNames,
    );
    final body = ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => !same
          ? const Center(
              child: Text('Vui lòng đăng nhập bằng tài khoản quản trị.'),
            )
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Text(
                    'Danh mục quản lý',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Chọn nhóm hồ sơ để xem thông tin và quản lý trạng thái.',
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    key: ValueKey('admin-directory-kind-$kind'),
                    initialValue: kind,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Nhóm hồ sơ',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Cơ sở thể thao')),
                      DropdownMenuItem(value: 1, child: Text('Chủ sân')),
                      DropdownMenuItem(
                        value: 2,
                        child: Text('Tài khoản người dùng'),
                      ),
                      DropdownMenuItem(value: 3, child: Text('Đánh giá sân')),
                      DropdownMenuItem(
                        value: 4,
                        child: Text('Quản lý loại sân'),
                      ),
                      DropdownMenuItem(
                        value: 5,
                        child: Text('Quản lý hoạt động'),
                      ),
                      DropdownMenuItem(value: 6, child: Text('Hội nhóm')),
                      DropdownMenuItem(value: 7, child: Text('Yêu cầu hỗ trợ')),
                      DropdownMenuItem(
                        value: 8,
                        child: Text('Bài viết cộng đồng'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v == null) return;
                            if (v > 2) {
                              widget.onKind?.call(v);
                              return;
                            }
                            setState(() {
                              kind = v;
                              page = 1;
                              items = [];
                              total = 0;
                              query = '';
                              state = role = 'all';
                              hideTestNames = false;
                              search.clear();
                            });
                            unawaited(load());
                          },
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('admin-directory-search'),
                    controller: search,
                    onChanged: (v) => setState(() => query = v),
                    decoration: InputDecoration(
                      labelText: 'Tìm trong trang hiện tại',
                      hintText: kind == 0
                          ? 'Tên cơ sở, địa chỉ hoặc mã hồ sơ'
                          : 'Tên, tài khoản, số điện thoại hoặc mã',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Xóa từ khóa',
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() {
                                query = '';
                                search.clear();
                              }),
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in {
                        'all': 'Tất cả',
                        'active': kind == 0 ? 'Không bị khóa' : 'Hoạt động',
                        'locked': 'Đã tạm khóa',
                      }.entries)
                        ChoiceChip(
                          key: ValueKey('admin-directory-state-${e.key}'),
                          label: Text(e.value),
                          selected: state == e.key,
                          onSelected: (_) => setState(() => state = e.key),
                        ),
                    ],
                  ),
                  if (kind == 2)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: DropdownButtonFormField<String>(
                        initialValue: role,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Vai trò trong trang',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'all',
                            child: Text('Tất cả vai trò'),
                          ),
                          for (final e in adminDirectoryRoles.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => role = v);
                        },
                      ),
                    ),
                  CheckboxListTile(
                    key: const Key('admin-directory-hide-test-names'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Ẩn tên có nhãn kiểm thử'),
                    value: hideTestNames,
                    onChanged: (v) =>
                        setState(() => hideTestNames = v ?? false),
                  ),
                  Text(
                    'Hiện ${shown.length}/${items.length} hồ sơ của trang $page · Tổng $total hồ sơ.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Mỗi trang tối đa 20 hồ sơ. Tìm kiếm và bộ lọc chỉ áp dụng cho trang đang xem.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) ...[
                    Text(error!, style: const TextStyle(color: Colors.red)),
                    TextButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ],
                  if (!busy && error == null && shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        items.isEmpty ? 'Chưa có hồ sơ trong danh mục này.' : 'Không có hồ sơ phù hợp trên trang này. Hãy đổi bộ lọc hoặc chuyển trang.',
                      ),
                    ),
                  for (final row in shown)
                    AdminDirectoryRecord(
                      row: row,
                      kind: kind,
                      busy: busy,
                      onStatus: () => status(row),
                    ),
                  _pages(page, total, busy, (p) {
                    setState(() {
                      page = p;
                      items = [];
                    });
                    unawaited(load());
                  }),
                  const SizedBox(height: 12),
                  Card(
                    color: const Color(0xffe6f6ed),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        kind == 0
                            ? 'Tạm khóa cơ sở ngừng nhận đặt mới. Trạng thái duyệt hồ sơ và việc chủ sân mở nhận đặt được hiển thị riêng.'
                            : kind == 1
                            ? 'Tạm khóa chủ sân ngừng nhận đặt mới tại các cơ sở và vô hiệu hóa quyền truy cập nhân viên thuộc chủ sân đó.'
                            : 'Vai trò cho biết phạm vi sử dụng tài khoản. Tạm khóa không xóa các lịch đã đặt.',
                      ),
                    ),
                  ),
                  const Text(
                    'Mọi thao tác khóa cần lý do và mật khẩu xác nhận; không tự hoàn tiền cho lịch cũ.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
    );
    if (!widget.embedded) {
      return Scaffold(
        appBar: _bar('Quản lý hệ thống'),
        body: SafeArea(child: body),
      );
    }
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppColors.green,
          child: const SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quản lý',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 22,
                    ),
                  ),
                  Text(
                    'Cơ sở và tài khoản trên hệ thống',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}
