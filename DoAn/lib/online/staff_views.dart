import 'booking_presentation.dart';
import '../screens/firebase_email_screen.dart';
import 'realtime_sync.dart';
import 'engagement_views.dart';
import 'communication_views.dart';
import '../screens/customer_social_screen.dart';
import 'shift_work_views.dart';
import 'account_views.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../widgets/design.dart';
import '../booking/demo_booking.dart';
import '../demo/demo_shifts.dart';
import '../screens/employee_shift_calendar.dart';
import 'booking_sync.dart';
import 'online_api.dart';
import 'synced_booking_views.dart';
import 'revenue_view.dart';

const staffPermissionNames = <String, String>{
  'schedule': 'Xem lịch sân và ca làm',
  'attendance': 'Điểm danh khách nhận sân',
  'onsite': 'Ghi nhận thu tại sân & duyệt chuyển khoản',
  'refund': 'Ghi nhận hoàn tiền đã duyệt',
  'reports': 'Xem báo cáo thu chi',
};
AppBar staffBar(String title, {List<Widget>? actions}) => AppBar(
  actions: actions,
  title: Text(title, maxLines: 2),
  toolbarHeight: 96,
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);

class ServerEmployeePortal extends StatefulWidget {
  const ServerEmployeePortal({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerEmployeePortal> createState() => _ServerEmployeePortalState();
}

class _ServerEmployeePortalState extends State<ServerEmployeePortal> {
  LiveRefreshBinding? _live;
  final phone = TextEditingController(), password = TextEditingController();
  bool busy = false;
  bool googleRunning = false;
  String? error;
  List<Map<String, dynamic>> shifts = [];
  String? shiftsActor;
  int? shiftsEpoch;
  Timer? timer;
  BookingSync get sync => widget.session.bookingSync!;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'staff', 'bookings', 'social', 'tournaments'},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      load();
    });
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  Future<void> load() async {
    if (busy || sync.user?.employee != true) return;
    final actor = sync.user!.id, epoch = sync.sessionEpoch;
    busy = true;
    try {
      await sync.refresh();
      if (sync.user?.id != actor || sync.sessionEpoch != epoch) return;
      final result = await sync.api.shifts();
      if (mounted && sync.user?.id == actor && sync.sessionEpoch == epoch) {
        setState(() {
          shiftsActor = actor;
          shiftsEpoch = epoch;
          shifts = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && sync.user?.id == actor && sync.sessionEpoch == epoch) {
        setState(() {
          shifts = [];
          error = e.toString();
        });
      }
    } finally {
      busy = false;
    }
  }

  Future<void> loginGoogle() async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      googleRunning = true;
      error = null;
    });
    try {
      await widget.session.authenticateGoogle(
        expectedRole: 'employee',
        completeProfile: (_) async => null,
      );
      if (mounted) {
        password.clear();
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
      }
    } finally {
      googleRunning = false;
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (mounted) {
      await load();
    }
  }

  Future<void> login() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.authenticateEmployee(
        phone.text.trim(),
        password.text,
      );
      if (mounted) {
        password.clear();
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
    await load();
  }

  @override
  void dispose() {
    if (googleRunning) {
      widget.session.cancelGoogleLogin();
    }
    _live?.dispose();
    timer?.cancel();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final u = sync.user;
      final employee = u?.employee == true;
      final demoShifts = [
        for (final s
            in shiftsActor == sync.user?.id && shiftsEpoch == sync.sessionEpoch
                ? shifts
                : <Map<String, dynamic>>[])
          DemoShift(
            id: s['id'] as String,
            employeeId: s['userId'] as String,
            start: DateTime.parse(s['start'] as String)
                .toUtc()
                .add(const Duration(hours: 7)),
            hours: s['hours'] as int,
            state: s['cancelled'] == true
                ? DemoShiftState.cancelled
                : s['checkedOutAt'] != null
                ? DemoShiftState.completed
                : s['checkedInAt'] != null
                ? DemoShiftState.checkedIn
                : DemoShiftState.scheduled,
            reason:
                '${s['venueName'] ?? sync.venues.where((v) => v.id == s['venueId']).firstOrNull?.name ?? s['venueId']} · ${s['note'] ?? ''}',
          ),
      ];
      return Scaffold(
        appBar: staffBar(
          employee ? 'Không gian nhân viên' : 'Đăng nhập nhân viên',
          actions: employee
              ? [CommunicationShortcuts(session: widget.session)]
              : null,
        ),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (!employee) ...[
                const Text('Tài khoản nhân viên do chủ sân cấp'),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(labelText: 'Số điện thoại'),
                ),
                TextField(
                  controller: password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(labelText: 'Mật khẩu'),
                  onSubmitted: (_) => login(),
                ),
                FilledButton(
                  onPressed: busy ? null : login,
                  child: Text(busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
                ),
                if (widget.session.googleAvailable)
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final ok = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FirebaseEmailScreen(
                                  session: widget.session,
                                  expectedRole: 'employee',
                                ),
                              ),
                            );
                            if (mounted && ok == true) await load();
                          },
                    child: const Text('Đăng nhập email đã xác minh'),
                  ),
                if (widget.session.googleAvailable)
                  staffWorkspaceAction(
                    key: const Key('employee-google-login'),
                    onPressed: busy ? null : loginGoogle,
                    icon: const Icon(Icons.login),
                    label: const Text('Đăng nhập Google'),
                  ),
              ] else ...[
                Text(u!.name, style: Theme.of(context).textTheme.titleLarge),
                Text('Được phân công ${u.venueIds.length} cơ sở'),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      widget.session.logout();
                      setState(() => shifts = []);
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Đăng xuất'),
                  ),
                ),
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Quyền được cấp',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final p in staffPermissionNames.entries)
                              if (u.can(p.key))
                                Chip(
                                  avatar: const Icon(
                                    Icons.check_circle_outline,
                                    color: AppColors.green,
                                    size: 16,
                                  ),
                                  label: Text(
                                    p.value,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                          ],
                        ),
                        if (!staffPermissionNames.keys.any((p) => u.can(p)))
                          const Text(
                            'Chưa được cấp quyền thao tác. Liên hệ chủ sân.',
                          ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Công việc của tôi',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                staffWorkspaceAction(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          OnlineAccountSecurityScreen(session: widget.session),
                    ),
                  ),
                  icon: const Icon(Icons.security),
                  label: const Text('Bảo mật tài khoản'),
                ),
                staffWorkspaceAction(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ServerEngagementScreen(
                        session: widget.session,
                        resource: 'tickets',
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.support_agent),
                  label: const Text('Hỗ trợ'),
                ),
                if (u.can('reports'))
                  staffWorkspaceAction(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ServerRevenueView(session: widget.session),
                      ),
                    ),
                    icon: const Icon(Icons.bar_chart),
                    label: const Text('Báo cáo thu chi'),
                  ),
                BookingSyncStatus(sync: sync),
                if (u.can('schedule')) ...[
                  if (sync.user?.owner == true ||
                      sync.user?.can('schedule') == true)
                    staffWorkspaceAction(
                      key: const Key('employee-tournaments'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ServerTournamentManager(session: widget.session),
                        ),
                      ),
                      icon: const Icon(Icons.emoji_events_outlined),
                      label: const Text('Giải đấu, đăng ký & lịch trận'),
                    ),

                  staffWorkspaceAction(
                    key: const Key('employee-social-tickets'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ServerSocialTickets(
                          session: widget.session,
                          manage: true,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.confirmation_number_outlined),
                    label: const Text('Vé social & check-in'),
                  ),
                  staffWorkspaceAction(
                    key: const Key('employee-shift-work'),
                    onPressed: () =>
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ServerShiftWorkScreen(session: widget.session),
                          ),
                        ).then((_) {
                          if (mounted) load();
                        }),
                    icon: const Icon(Icons.punch_clock_outlined),
                    label: const Text('Đổi ca & chấm công'),
                  ),
                  EmployeeShiftCalendar(
                    today: BookingSync.today(),
                    shifts: demoShifts,
                  ),
                  const Divider(),
                  const Text(
                    'Lịch sân được phân công · 100 lịch gần nhất',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (sync.bookings.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Chưa có lịch đặt ở cơ sở được giao.'),
                    ),
                  for (final b in sync.bookings)
                    ServerBookingCard(
                      booking: b,
                      manager: true,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => SyncedBookingDetail(
                            session: widget.session,
                            id: b.id,
                          ),
                        ),
                      ),
                    ),
                ] else
                  const Text(
                    'Bạn chưa được cấp quyền xem lịch. Liên hệ chủ sân.',
                  ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class ServerStaffDirectory extends StatefulWidget {
  const ServerStaffDirectory({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerStaffDirectory> createState() => _ServerStaffDirectoryState();
}

class _ServerStaffDirectoryState extends State<ServerStaffDirectory> {
  LiveRefreshBinding? _live;
  List<Map<String, dynamic>> rows = [], shifts = [];
  bool busy = false;
  String? error;
  Timer? timer;
  BookingSync get sync => widget.session.bookingSync!;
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
      load();
    });
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (busy || sync.user?.owner != true) return;
    final actor = sync.user!.id;
    setState(() => busy = true);
    try {
      await sync.refresh();
      final staff = await sync.api.staff();
      final nextShifts = await sync.api.shifts();
      if (mounted && sync.user?.id == actor) {
        setState(() {
          rows = staff;
          shifts = nextShifts;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(Map<String, dynamic>? row) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerStaffForm(session: widget.session, staff: row),
      ),
    );
    if (mounted) await load();
  }

  Future<void> assign(Map<String, dynamic> row) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerShiftForm(session: widget.session, staff: row),
      ),
    );
    if (mounted) await load();
  }

  Future<void> cancel(Map<String, dynamic> s) async {
    final actor = sync.user?.id;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy ca làm?'),
        content: const Text('Ca đã hủy vẫn được lưu trong lịch sử.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hủy ca'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || actor != sync.user?.id) return;
    setState(() => busy = true);
    try {
      await sync.api.cancelShift(s['id'] as String, s['revision'] as String);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
    await load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      if (sync.user?.owner != true) {
        return Scaffold(
          appBar: staffBar('Nhân viên'),
          body: const Center(child: Text('Vui lòng đăng nhập chủ sân.')),
        );
      }
      return Scaffold(
        appBar: staffBar('Nhân viên'),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              OutlinedButton.icon(
                key: const Key('owner-shift-work'),
                onPressed: busy
                    ? null
                    : () =>
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => ServerShiftWorkScreen(
                                session: widget.session,
                              ),
                            ),
                          ).then((_) {
                            if (mounted) load();
                          }),
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Yêu cầu đổi ca & chấm công'),
              ),
              FilledButton.icon(
                key: const Key('api-add-staff'),
                onPressed: busy ? null : () => open(null),
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Thêm nhân viên'),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (rows.isEmpty && !busy) const Text('Chưa có nhân viên.'),
              for (final s in rows)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s['name'] as String,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text('${s['phone']} · ${s['position']}'),
                        Text(
                          s['active'] == true
                              ? 'Đang hoạt động'
                              : 'Đã ngừng hoạt động',
                        ),
                        Text(
                          'Quyền: ${(s['permissions'] as List).map((p) => staffPermissionNames[p]).join(', ')}',
                        ),
                        Text(
                          'Cơ sở: ${(s['venueIds'] as List).map((id) => sync.managedVenues.where((v) => v.id == id).firstOrNull?.name ?? id).join(', ')}',
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            TextButton.icon(
                              onPressed: busy ? null : () => open(s),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Hồ sơ & phân quyền'),
                            ),
                            if (s['active'] == true)
                              TextButton.icon(
                                onPressed: busy ? null : () => assign(s),
                                icon: const Icon(Icons.event_available),
                                label: const Text('Phân ca'),
                              ),
                          ],
                        ),
                        for (final shift in shifts.where(
                          (x) => x['userId'] == s['id'],
                        ))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${_shiftTime(shift)} · ${shift['hours']} giờ · ${shiftStateLabel(shift)}',
                                ),
                                Text(
                                  sync.managedVenues
                                          .where(
                                            (v) => v.id == shift['venueId'],
                                          )
                                          .firstOrNull
                                          ?.name ??
                                      shift['venueId'] as String,
                                ),
                                if (shift['cancelled'] != true &&
                                    shift['checkedInAt'] == null &&
                                    DateTime.parse(shift['start'] as String)
                                        .isAfter(DateTime.now()))
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => cancel(shift),
                                      child: const Text('Hủy ca'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

String _shiftTime(Map<String, dynamic> s) {
  final d = DateTime.parse(s['start'] as String)
      .toUtc()
      .add(const Duration(hours: 7));
  return '${bookingDate(d)} · ${d.hour}:00';
}

class ServerStaffForm extends StatefulWidget {
  const ServerStaffForm({super.key, required this.session, this.staff});
  final DemoSession session;
  final Map<String, dynamic>? staff;
  @override
  State<ServerStaffForm> createState() => _ServerStaffFormState();
}

class _ServerStaffFormState extends State<ServerStaffForm> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, phone, position, password;
  late final String? actor;
  late bool active;
  late Set<String> permissions, venues;
  final requestId = const Uuid().v4();
  bool busy = false, uncertain = false, blocked = false;
  String? error;
  Map<String, Object?>? pending;
  @override
  void initState() {
    super.initState();
    final s = widget.staff;
    actor = widget.session.bookingSync!.user?.id;
    name = TextEditingController(text: s?['name'] as String?);
    phone = TextEditingController(text: s?['phone'] as String?);
    position = TextEditingController(
      text: s?['position'] as String? ?? 'Nhân viên sân',
    );
    password = TextEditingController();
    active = s?['active'] as bool? ?? true;
    permissions = (s?['permissions'] as List? ?? ['schedule'])
        .cast<String>()
        .toSet();
    venues = (s?['venueIds'] as List? ?? []).cast<String>().toSet();
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    position.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || blocked || !form.currentState!.validate()) return;
    final sync = widget.session.bookingSync!;
    if (actor != sync.user?.id || sync.user?.owner != true) return;
    if (venues.isEmpty) {
      setState(() => error = 'Chọn ít nhất một cơ sở.');
      return;
    }
    pending ??= {
      'requestId': requestId,
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'position': position.text.trim(),
      'active': active,
      'permissions': permissions.toList(),
      'venueIds': venues.toList(),
      if (password.text.isNotEmpty) 'password': password.text,
      if (widget.staff != null) 'revision': widget.staff!['revision'],
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.api.saveStaff(widget.staff?['id'] as String?, pending!);
      if (mounted && actor == sync.user?.id) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          uncertain = e is OnlineFailure && e.uncertain;
          blocked =
              e is OnlineFailure && [401, 403, 404, 409].contains(e.status);
          if (!uncertain && !blocked) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    final locked = busy || uncertain || blocked;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: staffBar(
          widget.staff == null ? 'Thêm nhân viên' : 'Hồ sơ & phân quyền',
        ),
        body: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (error != null)
                Text(
                  '$error${blocked ? ' Quay lại tải hồ sơ mới.' : ''}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              TextFormField(
                controller: name,
                enabled: !locked,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Họ tên'),
                validator: (v) =>
                    (v?.trim().length ?? 0) < 2 ? 'Nhập ít nhất 2 ký tự' : null,
              ),
              TextFormField(
                controller: phone,
                enabled: !locked,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại đăng nhập',
                ),
                validator: (v) =>
                    RegExp(r'^0[35789]\d{8}$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'Nhập số điện thoại Việt Nam 10 chữ số',
              ),
              TextFormField(
                controller: position,
                enabled: !locked,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Chức vụ'),
                validator: (v) =>
                    (v?.trim().length ?? 0) < 2 ? 'Nhập chức vụ' : null,
              ),
              TextFormField(
                controller: password,
                enabled: !locked,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: widget.staff == null
                      ? 'Mật khẩu'
                      : 'Mật khẩu mới (bỏ trống để giữ nguyên)',
                ),
                validator: (v) => widget.staff != null && (v?.isEmpty ?? true)
                    ? null
                    : (v?.length ?? 0) < 8 || (v?.length ?? 0) > 128
                    ? 'Mật khẩu từ 8 đến 128 ký tự'
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Đang hoạt động'),
                value: active,
                onChanged: locked ? null : (v) => setState(() => active = v),
              ),
              const Text(
                'Quyền thao tác',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final p in staffPermissionNames.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(p.value),
                  value: permissions.contains(p.key),
                  onChanged: locked
                      ? null
                      : (v) => setState(() {
                          if (v == true) {
                            permissions.add(p.key);
                            permissions.add('schedule');
                          } else {
                            permissions.remove(p.key);
                            if (p.key == 'schedule') permissions.clear();
                          }
                        }),
                ),
              const Text(
                'Cơ sở được phân công',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final v in sync.managedVenues)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(v.name),
                  value: venues.contains(v.id),
                  onChanged: locked
                      ? null
                      : (yes) => setState(() {
                          if (yes == true) {
                            venues.add(v.id);
                          } else {
                            venues.remove(v.id);
                          }
                        }),
                ),
              const Text(
                'Ngừng hoạt động hoặc đổi mật khẩu sẽ vô hiệu hóa phiên đăng nhập cũ. Hãy hủy ca tương lai trước khi gỡ cơ sở.',
              ),
              FilledButton(
                key: const Key('api-save-staff'),
                onPressed: busy || blocked ? null : save,
                child: Text(
                  busy
                      ? 'Đang lưu…'
                      : uncertain
                      ? 'Thử lại yêu cầu cũ'
                      : 'Lưu nhân viên',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServerShiftForm extends StatefulWidget {
  const ServerShiftForm({
    super.key,
    required this.session,
    required this.staff,
  });
  final DemoSession session;
  final Map<String, dynamic> staff;
  @override
  State<ServerShiftForm> createState() => _ServerShiftFormState();
}

class _ServerShiftFormState extends State<ServerShiftForm> {
  late DateTime day = BookingSync.today().add(const Duration(days: 1));
  int hour = 8, hours = 8;
  String? venue, error;
  bool busy = false, locked = false;
  final note = TextEditingController();
  final id = const Uuid().v4();
  Map<String, Object?>? pending;
  late final actor = widget.session.bookingSync!.user?.id;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final sync = widget.session.bookingSync!;
    if (busy || actor != sync.user?.id) return;
    if (venue == null) {
      setState(() => error = 'Chọn cơ sở.');
      return;
    }
    pending ??= {
      'requestId': id,
      'userId': widget.staff['id'],
      'venueId': venue,
      'start':
          '${BookingSync.date(day)}T${hour.toString().padLeft(2, '0')}:00:00+07:00',
      'hours': hours,
      'note': note.text.trim(),
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.api.assignShift(pending!);
      if (mounted && actor == sync.user?.id) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          locked = e is OnlineFailure && e.uncertain;
          if (!locked) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.session.bookingSync!.managedVenues
        .where(
          (v) => (widget.staff['venueIds'] as List).contains(v.id) && v.active,
        )
        .toList();
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: staffBar('Phân ca'),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.staff['name'] as String,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            DropdownButtonFormField<String>(
              initialValue: venue,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cơ sở'),
              items: [
                for (final v in choices)
                  DropdownMenuItem(
                    value: v.id,
                    child: Text(
                      v.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => venue = v),
            ),
            OutlinedButton(
              onPressed: busy || locked
                  ? null
                  : () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: day,
                        firstDate: BookingSync.today(),
                        lastDate: BookingSync.today().add(
                          const Duration(days: 90),
                        ),
                      );
                      if (d != null && mounted) setState(() => day = d);
                    },
              child: Text('Ngày: ${bookingDate(day)}'),
            ),
            DropdownButtonFormField<int>(
              initialValue: hour,
              decoration: const InputDecoration(labelText: 'Giờ bắt đầu'),
              items: [
                for (var h = 0; h < 24; h++)
                  DropdownMenuItem(value: h, child: Text('$h:00')),
              ],
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => hour = v!),
            ),
            DropdownButtonFormField<int>(
              initialValue: hours,
              decoration: const InputDecoration(labelText: 'Số giờ làm'),
              items: [
                for (var h = 1; h <= 12; h++)
                  DropdownMenuItem(value: h, child: Text('$h giờ')),
              ],
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => hours = v!),
            ),
            TextField(
              controller: note,
              enabled: !busy && !locked,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
            const Text(
              'Ca phải nằm trong giờ mở cửa và không trùng ca đã phân công cho nhân viên.',
            ),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(
                busy
                    ? 'Đang lưu…'
                    : locked
                    ? 'Thử lại yêu cầu cũ'
                    : 'Lưu phân ca',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget staffWorkspaceAction({
  Key? key,
  required VoidCallback? onPressed,
  required Widget icon,
  required Widget label,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: OutlinedButton.icon(
    key: key,
    onPressed: onPressed,
    icon: icon,
    label: label,
    style: OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.darkGreen,
      minimumSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      side: const BorderSide(color: AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  ),
);
