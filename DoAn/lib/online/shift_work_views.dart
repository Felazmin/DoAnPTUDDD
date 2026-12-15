import 'realtime_sync.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'online_api.dart';
import 'booking_sync.dart';

String shiftStateLabel(Map<String, dynamic> s) => s['cancelled'] == true
    ? 'Đã hủy ca'
    : s['checkedOutAt'] != null
    ? 'Hoàn thành'
    : s['checkedInAt'] != null
    ? 'Đã vào ca'
    : 'Chưa vào ca';
String _state(String s) =>
    const {
      'pending': 'Chờ duyệt',
      'approved': 'Đã duyệt',
      'rejected': 'Từ chối',
      'withdrawn': 'Đã rút',
    }[s] ??
    s;
DateTime _vn(String raw) =>
    DateTime.parse(raw).toUtc().add(const Duration(hours: 7));
String _stamp(Object? raw) => raw == null
    ? 'Chưa ghi nhận'
    : '${bookingDate(_vn(raw as String))} · ${bookingTime(_vn(raw))}';
String _time(Object? raw, int hours) {
  final d = _vn(raw as String);
  return '${bookingDate(d)} · ${bookingTime(d)}–${bookingTime(d.add(Duration(hours: hours)))}';
}

AppBar _bar(String title) => AppBar(
  title: Text(title, maxLines: 2),
  toolbarHeight: 96,
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
String _error(Object e) => e is OnlineFailure
    ? e.message
    : 'Chưa nhận được kết quả. Tải lại hoặc thử lại cùng yêu cầu.';
Widget _card(List<Widget> children) => Card(
  color: Colors.white,
  margin: const EdgeInsets.only(bottom: 12),
  child: Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

class ServerShiftWorkScreen extends StatefulWidget {
  const ServerShiftWorkScreen({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerShiftWorkScreen> createState() => _ServerShiftWorkScreenState();
}

class _ServerShiftWorkScreenState extends State<ServerShiftWorkScreen> {
  LiveRefreshBinding? _live;
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get owner => sync.user?.owner == true;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      (owner || sync.user?.employee == true);
  late DateTime week = BookingSync.today().subtract(
    Duration(days: BookingSync.today().weekday - 1),
  );
  late String filter = owner ? 'pending' : 'all';
  int page = 1, total = 0;
  List<Map<String, dynamic>> shifts = [], requests = [];
  Map<String, String> names = {};
  bool busy = false;
  String? error;
  Timer? timer;
  Map<String, Object?>? pending;
  String? pendingPath, pendingAction, pendingId;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'staff'},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(load());
      }
    });
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          !busy &&
          pending == null) {
        unawaited(load());
      }
    });
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    super.dispose();
  }

  Future<void> read() async {
    final next = await sync.api.weekShifts(
      week,
      week.add(const Duration(days: 6)),
    );
    final changes = await sync.api.shiftChanges(filter, page);
    final people = owner ? await sync.api.staff() : <Map<String, dynamic>>[];
    if (!mounted || !same) return;
    setState(() {
      shifts = next;
      requests = (changes['items'] as List).cast<Map<String, dynamic>>();
      total = changes['total'] as int;
      names = {for (final p in people) p['id'] as String: p['name'] as String};
    });
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      await sync.refresh();
      if (!same) return;
      await read();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted && same) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> mutate(
    String path,
    String id,
    Map<String, Object?> body, {
    String? action,
  }) async {
    if (!same || busy) return;
    pending ??= body;
    pendingPath ??= path;
    pendingId ??= id;
    pendingAction ??= action;
    setState(() => busy = true);
    try {
      switch (pendingPath) {
        case 'clock':
          await sync.api.clockShift(pendingId!, pendingAction!, pending!);
          break;
        case 'decision':
          await sync.api.reviewShiftChange(pendingId!, pending!);
          break;
        case 'withdraw':
          await sync.api.withdrawShiftChange(pendingId!, pending!);
          break;
      }
      if (!same) return;
      pending = null;
      pendingPath = null;
      pendingAction = null;
      pendingId = null;
      await read();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = _error(e);
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            pendingPath = null;
            pendingId = null;
            pendingAction = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> clock(Map<String, dynamic> s, String action) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'in' ? 'Xác nhận vào ca?' : 'Xác nhận ra ca?'),
        content: const Text(
          'Thời điểm sẽ được ghi theo giờ máy chủ và không chỉnh sửa trên điện thoại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            key: const Key('clock-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || !same) return;
    await mutate('clock', s['id'] as String, {
      'requestId': const Uuid().v4(),
      'revision': s['revision'],
    }, action: action);
  }

  Future<void> review(Map<String, dynamic> r, bool approve) async {
    final note = await _note(
      context,
      approve ? 'Duyệt đổi ca' : 'Từ chối đổi ca',
    );
    if (note == null || !mounted || !same) return;
    await mutate('decision', r['id'] as String, {
      'requestId': const Uuid().v4(),
      'revision': r['revision'],
      'approve': approve,
      'note': note,
    });
  }

  Future<void> request(Map<String, dynamic> s) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ServerShiftChangeForm(session: widget.session, shift: s),
      ),
    );
    if (mounted && same) await load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: _bar('Đổi ca & chấm công'),
        body: !same
            ? const Center(child: Text('Vui lòng đăng nhập lại.'))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (error != null)
                      Text(
                        error!,
                        key: const Key('shift-work-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (pending != null) ...[
                      const Text(
                        'Chưa xác định kết quả. Thử lại giữ nguyên mã yêu cầu; các thao tác khác tạm khóa.',
                      ),
                      FilledButton(
                        key: const Key('shift-work-retry'),
                        onPressed: busy
                            ? null
                            : () => mutate(
                                pendingPath!,
                                pendingId!,
                                pending!,
                                action: pendingAction,
                              ),
                        child: const Text('Thử lại thao tác đã gửi'),
                      ),
                    ],
                    const Text(
                      'Chấm công nhân viên',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const Text(
                      'Vào ca sớm tối đa 15 phút; ra ca sau khi ca kết thúc. Đây là chấm công ca làm, độc lập với điểm danh khách nhận sân.',
                    ),
                    Row(
                      children: [
                        IconButton(
                          key: const Key('shift-week-prev'),
                          onPressed: busy || pending != null
                              ? null
                              : () {
                                  setState(
                                    () => week = week.subtract(
                                      const Duration(days: 7),
                                    ),
                                  );
                                  unawaited(load());
                                },
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Text(
                            '${bookingDate(week)} – ${bookingDate(week.add(const Duration(days: 6)))}',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        IconButton(
                          key: const Key('shift-week-next'),
                          onPressed: busy || pending != null
                              ? null
                              : () {
                                  setState(
                                    () => week = week.add(
                                      const Duration(days: 7),
                                    ),
                                  );
                                  unawaited(load());
                                },
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    Text(
                      '${shifts.where((s) => s['cancelled'] != true).length} ca trong tuần',
                    ),
                    if (shifts.isEmpty && !busy)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Tuần này chưa có ca làm.'),
                      ),
                    for (final s in shifts)
                      _card([
                        if (owner)
                          Text(
                            names[s['userId']] ?? 'Nhân viên',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        Text(
                          s['venueName'] as String? ?? s['venueId'] as String,
                        ),
                        Text(
                          _time(s['start'], s['hours'] as int),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(shiftStateLabel(s)),
                        Text('Vào ca: ${_stamp(s['checkedInAt'])}'),
                        Text('Ra ca: ${_stamp(s['checkedOutAt'])}'),
                        if ((s['lateMinutes'] as int? ?? 0) > 0)
                          Text('Vào muộn ${s['lateMinutes']} phút'),
                        if (!owner && s['cancelled'] != true)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (s['checkedInAt'] == null)
                                FilledButton(
                                  key: Key('shift-in-${s['id']}'),
                                  onPressed:
                                      busy ||
                                          pending != null ||
                                          s['canClockIn'] != true
                                      ? null
                                      : () => clock(s, 'in'),
                                  child: const Text('Vào ca'),
                                ),
                              if (s['checkedInAt'] != null &&
                                  s['checkedOutAt'] == null)
                                FilledButton(
                                  key: Key('shift-out-${s['id']}'),
                                  onPressed:
                                      busy ||
                                          pending != null ||
                                          s['canClockOut'] != true
                                      ? null
                                      : () => clock(s, 'out'),
                                  child: const Text('Ra ca'),
                                ),
                              if (s['checkedInAt'] == null &&
                                  DateTime.parse(s['start'] as String)
                                      .isAfter(DateTime.now()))
                                OutlinedButton(
                                  key: Key('shift-change-${s['id']}'),
                                  onPressed: busy || pending != null
                                      ? null
                                      : () => request(s),
                                  child: const Text('Xin đổi ca'),
                                ),
                            ],
                          ),
                      ]),
                    const SizedBox(height: 16),
                    Text(
                      owner ? 'Duyệt yêu cầu đổi ca' : 'Yêu cầu đổi ca của tôi',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: filter,
                      isExpanded: true,
                      items: [
                        for (final s in [
                          'all',
                          'pending',
                          'approved',
                          'rejected',
                          'withdrawn',
                        ])
                          DropdownMenuItem(
                            value: s,
                            child: Text(s == 'all' ? 'Tất cả' : _state(s)),
                          ),
                      ],
                      onChanged: busy || pending != null
                          ? null
                          : (s) {
                              setState(() {
                                filter = s!;
                                page = 1;
                              });
                              unawaited(load());
                            },
                    ),
                    for (final r in requests)
                      _card([
                        Text(
                          '${r['employeeName']} · ${_state(r['state'] as String)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text('${r['venueName']}'),
                        Text(
                          'Ca gốc: ${_time(r['originalStart'], r['originalHours'] as int)}',
                        ),
                        Text(
                          'Đề xuất: ${_time(r['proposedStart'], r['proposedHours'] as int)}',
                        ),
                        Text('Lý do: ${r['reason']}'),
                        if ((r['reviewNote'] as String? ?? '').isNotEmpty)
                          Text('Phản hồi: ${r['reviewNote']}'),
                        if (r['state'] == 'pending')
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (owner) ...[
                                FilledButton(
                                  key: Key('shift-approve-${r['id']}'),
                                  onPressed: busy || pending != null
                                      ? null
                                      : () => review(r, true),
                                  child: const Text('Duyệt đổi ca'),
                                ),
                                OutlinedButton(
                                  onPressed: busy || pending != null
                                      ? null
                                      : () => review(r, false),
                                  child: const Text('Từ chối'),
                                ),
                              ] else
                                TextButton(
                                  key: Key('shift-withdraw-${r['id']}'),
                                  onPressed: busy || pending != null
                                      ? null
                                      : () => mutate(
                                          'withdraw',
                                          r['id'] as String,
                                          {
                                            'requestId': const Uuid().v4(),
                                            'revision': r['revision'],
                                          },
                                        ),
                                  child: const Text('Rút yêu cầu'),
                                ),
                            ],
                          ),
                      ]),
                    if (requests.isEmpty && !busy)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Chưa có yêu cầu ở trạng thái này.'),
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: busy || pending != null || page <= 1
                              ? null
                              : () {
                                  page--;
                                  unawaited(load());
                                },
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Flexible(
                          child: Text(
                            'Trang $page / ${((total + 19) ~/ 20).clamp(1, 99999)} · $total yêu cầu',
                          ),
                        ),
                        IconButton(
                          onPressed:
                              busy || pending != null || page * 20 >= total
                              ? null
                              : () {
                                  page++;
                                  unawaited(load());
                                },
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}

Future<String?> _note(BuildContext context, String title) async {
  final text = TextEditingController();
  final form = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, maxLines: 2),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: TextFormField(
            key: const Key('shift-review-note'),
            controller: text,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Nhận xét *'),
            validator: (s) =>
                (s?.trim().length ?? 0) < 5 ? 'Nhập ít nhất 5 ký tự' : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          key: const Key('shift-review-confirm'),
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(ctx, text.text.trim());
            }
          },
          child: const Text('Xác nhận'),
        ),
      ],
    ),
  );
  Future<void>.delayed(const Duration(milliseconds: 400), text.dispose);
  return result;
}

class ServerShiftChangeForm extends StatefulWidget {
  const ServerShiftChangeForm({
    super.key,
    required this.session,
    required this.shift,
  });
  final DemoSession session;
  final Map<String, dynamic> shift;
  @override
  State<ServerShiftChangeForm> createState() => _ServerShiftChangeFormState();
}

class _ServerShiftChangeFormState extends State<ServerShiftChangeForm> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.employee == true;
  late DateTime day = () {
    final original = _vn(widget.shift['start'] as String);
    final proposed = DateTime(
      original.year,
      original.month,
      original.day,
    ).add(const Duration(days: 1));
    final last = BookingSync.today().add(const Duration(days: 90));
    return proposed.isAfter(last) ? last : proposed;
  }();
  late int hour = _vn(widget.shift['start'] as String).hour,
      hours = widget.shift['hours'] as int;
  final reason = TextEditingController();
  final form = GlobalKey<FormState>();
  Map<String, Object?>? pending;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (!same || busy) return;
    if (pending == null && !form.currentState!.validate()) return;
    pending ??= {
      'requestId': const Uuid().v4(),
      'revision': widget.shift['revision'],
      'start':
          '${BookingSync.date(day)}T${hour.toString().padLeft(2, '0')}:00:00+07:00',
      'hours': hours,
      'reason': reason.text.trim(),
    };
    setState(() => busy = true);
    try {
      await sync.api.requestShiftChange(widget.shift['id'] as String, pending!);
      if (mounted && same) Navigator.pop(context);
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: _bar('Xin đổi ca'),
        body: !same
            ? const Center(child: Text('Vui lòng đăng nhập lại.'))
            : Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      '${widget.shift['venueName'] ?? widget.shift['venueId']}',
                    ),
                    Text(
                      'Ca hiện tại: ${_time(widget.shift['start'], widget.shift['hours'] as int)}',
                    ),
                    const Text(
                      'Đề xuất khung giờ mới cho ca của bạn tại cùng cơ sở. Ca cũ vẫn giữ nguyên trong lúc chờ chủ sân duyệt.',
                    ),
                    if (error != null)
                      Text(error!, key: const Key('shift-change-error')),
                    if (busy) const LinearProgressIndicator(),
                    OutlinedButton(
                      onPressed: busy || pending != null
                          ? null
                          : () async {
                              final selected = await showDatePicker(
                                context: context,
                                initialDate: day,
                                firstDate: BookingSync.today(),
                                lastDate: BookingSync.today().add(
                                  const Duration(days: 90),
                                ),
                              );
                              if (selected != null && mounted) {
                                setState(() => day = selected);
                              }
                            },
                      child: Text('Ngày đề xuất: ${bookingDate(day)}'),
                    ),
                    DropdownButtonFormField<int>(
                      initialValue: hour,
                      decoration: const InputDecoration(
                        labelText: 'Giờ bắt đầu',
                      ),
                      items: [
                        for (var h = 0; h < 24; h++)
                          DropdownMenuItem(
                            value: h,
                            child: Text('${h.toString().padLeft(2, '0')}:00'),
                          ),
                      ],
                      onChanged: busy || pending != null
                          ? null
                          : (v) => setState(() => hour = v!),
                    ),
                    DropdownButtonFormField<int>(
                      initialValue: hours,
                      decoration: const InputDecoration(
                        labelText: 'Số giờ làm',
                      ),
                      items: [
                        for (var h = 1; h <= 12; h++)
                          DropdownMenuItem(value: h, child: Text('$h giờ')),
                      ],
                      onChanged: busy || pending != null
                          ? null
                          : (v) => setState(() => hours = v!),
                    ),
                    TextFormField(
                      key: const Key('shift-change-reason'),
                      controller: reason,
                      enabled: !busy && pending == null,
                      maxLength: 300,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Lý do đổi ca *',
                      ),
                      validator: (s) => (s?.trim().length ?? 0) < 5
                          ? 'Nhập lý do ít nhất 5 ký tự'
                          : null,
                    ),
                    FilledButton(
                      key: const Key('shift-change-send'),
                      onPressed: busy ? null : send,
                      child: Text(
                        pending == null
                            ? 'Gửi yêu cầu đổi ca'
                            : 'Thử lại yêu cầu đã gửi',
                      ),
                    ),
                    if (pending != null)
                      const Text(
                        'Giữ nguyên nội dung khi thử lại để tránh tạo yêu cầu trùng.',
                      ),
                  ],
                ),
              ),
      ),
    ),
  );
}
