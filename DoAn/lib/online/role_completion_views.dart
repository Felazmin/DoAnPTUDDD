import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../demo/demo_facilities.dart' show facilitySports;
import '../screens/customer_social_screen.dart';
import '../widgets/design.dart';
import 'api_snapshot.dart';
import 'engagement_views.dart';
import 'online_api.dart';
import 'review_views.dart';

const roleManagementKinds = {
  0: 'Quản lý sân',
  1: 'Quản lý chủ sân',
  2: 'Quản lý người dùng',
  3: 'Quản lý đánh giá',
  4: 'Quản lý loại sân',
  5: 'Quản lý hoạt động',
  6: 'Quản lý hội nhóm',
  7: 'Yêu cầu hỗ trợ',
  8: 'Kiểm duyệt bài viết',
};
const courtTypeStates = {
  'all': 'Tất cả',
  'draft': 'Nháp',
  'pending': 'Chờ duyệt',
  'approved': 'Đã duyệt',
  'rejected': 'Từ chối',
  'supplement': 'Cần bổ sung',
  'suspended': 'Tạm ngưng',
};
String roleActivityTime(String raw) {
  final local = DateTime.parse(raw).toUtc().add(const Duration(hours: 7));
  return '${bookingDate(local)} · ${bookingTime(local)} (giờ Việt Nam)';
}

AppBar roleBar(String title) => AppBar(
  toolbarHeight: 104,
  title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
Widget roleKindPicker(int kind, ValueChanged<int>? change) =>
    DropdownButtonFormField<int>(
      key: ValueKey('role-management-$kind'),
      initialValue: kind,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Loại quản lý'),
      items: [
        for (final e in roleManagementKinds.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) change?.call(v);
      },
    );
Widget rolePages(int page, int total, bool busy, ValueChanged<int> change) =>
    Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.center,
      children: [
        IconButton(
          tooltip: 'Trang trước',
          onPressed: busy || page <= 1 ? null : () => change(page - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Text('Trang $page · $total mục'),
        IconButton(
          tooltip: 'Trang sau',
          onPressed: busy || page * 20 >= total ? null : () => change(page + 1),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
Widget roleCard(List<Widget> children) => Card(
  color: Colors.white,
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

class ServerCourtTypeDirectory extends StatefulWidget {
  const ServerCourtTypeDirectory({
    super.key,
    required this.session,
    this.onKind,
    this.initialState = 'all',
  });
  final DemoSession session;
  final ValueChanged<int>? onKind;
  final String initialState;
  @override
  State<ServerCourtTypeDirectory> createState() => _CourtTypeDirectoryState();
}

class _CourtTypeDirectoryState extends State<ServerCourtTypeDirectory> {
  int page = 1, revision = 0;
  String search = '';
  late String state = widget.initialState;
  Future<void> edit([
    Map<String, dynamic>? item,
    bool transition = false,
  ]) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerCourtTypeForm(
          session: widget.session,
          item: item,
          transition: transition,
        ),
      ),
    );
    if (mounted && result == true) setState(() => revision++);
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!, role = sync.user?.role ?? '';
    if (!['owner', 'admin'].contains(role)) {
      return Scaffold(
        appBar: roleBar('Loại sân'),
        body: const Center(child: Text('Cần đăng nhập chủ sân hoặc Admin.')),
      );
    }
    return Scaffold(
      appBar: roleBar('Quản lý loại sân'),
      body: ApiSnapshot(
        session: widget.session,
        role: role,
        identity: '$page/$search/$state/$revision',
        scopes: const {'court-types'},
        load: () => sync.api.engagementList(
          'manage/court-types',
          page: page,
          search: search,
          filters: {'state': state},
        ),
        builder: (c, data, busy, error, reload) => RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (widget.onKind != null) roleKindPicker(4, widget.onKind),
              const Text(
                'Danh mục loại sân trên máy chủ. Chủ sân lưu nháp và gửi duyệt; Admin phê duyệt hoặc yêu cầu bổ sung.',
              ),
              if (role == 'owner')
                FilledButton.icon(
                  key: const Key('server-court-type-add'),
                  onPressed: busy ? null : () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Đề xuất loại sân'),
                ),
              TextField(
                key: const Key('server-court-type-search'),
                decoration: const InputDecoration(
                  labelText: 'Tìm tên hoặc môn',
                ),
                onSubmitted: (v) => setState(() {
                  search = v.trim();
                  page = 1;
                }),
              ),
              DropdownButtonFormField<String>(
                key: const Key('server-court-type-state'),
                initialValue: state,
                isExpanded: true,
                items: [
                  for (final e in courtTypeStates.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        state = v!;
                        page = 1;
                      }),
              ),
              snapshotStatus(busy, error, reload),
              if (data != null && (data['items'] as List).isEmpty)
                const Text('Chưa có loại sân phù hợp.'),
              for (final t
                  in (data?['items'] as List? ?? [])
                      .cast<Map<String, dynamic>>())
                roleCard([
                  Text(
                    t['name'] as String,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  Text('${t['sport']} · ${courtTypeStates[t['state']]}'),
                  Text(t['description'] as String),
                  if ((t['reason'] as String? ?? '').isNotEmpty)
                    Text('Lý do: ${t['reason']}'),
                  if (role == 'owner' &&
                      ['draft', 'rejected', 'supplement'].contains(t['state']))
                    TextButton(
                      onPressed: busy ? null : () => edit(t),
                      child: const Text('Chỉnh sửa'),
                    ),
                  if (role == 'owner' &&
                          ['draft', 'pending'].contains(t['state']) ||
                      role == 'admin' &&
                          [
                            'pending',
                            'approved',
                            'suspended',
                          ].contains(t['state']))
                    TextButton(
                      key: ValueKey('court-type-action-${t['id']}'),
                      onPressed: busy ? null : () => edit(t, true),
                      child: Text(
                        role == 'admin'
                            ? 'Xử lý loại sân'
                            : t['state'] == 'draft'
                            ? 'Gửi duyệt'
                            : 'Rút về nháp',
                      ),
                    ),
                ]),
              rolePages(
                page,
                data?['total'] as int? ?? 0,
                busy,
                (p) => setState(() => page = p),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServerCourtTypeForm extends StatefulWidget {
  const ServerCourtTypeForm({
    super.key,
    required this.session,
    this.item,
    this.transition = false,
  });
  final DemoSession session;
  final Map<String, dynamic>? item;
  final bool transition;
  @override
  State<ServerCourtTypeForm> createState() => _CourtTypeFormState();
}

class _CourtTypeFormState extends State<ServerCourtTypeForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
        text: widget.item?['name'] as String? ?? '',
      ),
      description = TextEditingController(
        text: widget.item?['description'] as String? ?? '',
      );
  final reason = TextEditingController();
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  late String sport = widget.item?['sport'] as String? ?? facilitySports.first;
  late final List<String> decisions = sync.user?.role == 'admin'
      ? (widget.item?['state'] == 'pending'
            ? ['approved', 'supplement', 'rejected']
            : (widget.item?['state'] == 'approved'
                  ? ['suspended']
                  : ['approved']))
      : (widget.item?['state'] == 'pending' ? ['draft'] : ['pending']);
  late String decision = decisions.first;
  bool busy = false;
  String? error;
  Map<String, Object?>? pending;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      ['owner', 'admin'].contains(sync.user?.role);
  bool get locked => busy || pending != null;
  @override
  void dispose() {
    name.dispose();
    description.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!same || busy) return;
    if (pending == null) {
      if (!form.currentState!.validate()) return;
      pending = {
        'requestId': const Uuid().v4(),
        'revision': widget.item?['revision'] ?? '',
        if (widget.transition) ...{
          'state': decision,
          'reason': reason.text.trim(),
        } else ...{
          'name': name.text.trim(),
          'sport': sport,
          'description': description.text.trim(),
        },
      };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = widget.item?['id'];
      await sync.api.engagementWrite(
        id == null
            ? 'POST'
            : widget.transition
            ? 'POST'
            : 'PUT',
        id == null
            ? 'court-types'
            : 'court-types/$id${widget.transition ? '/transition' : ''}',
        pending!,
      );
      if (mounted && same) Navigator.pop(context, true);
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = e is OnlineFailure
              ? e.message
              : 'Chưa xác nhận được kết quả. Thử lại cùng yêu cầu.';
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
    builder: (c, _) => Scaffold(
      appBar: roleBar(
        widget.transition ? 'Xử lý loại sân' : 'Đề xuất loại sân',
      ),
      body: !same
          ? const Center(child: Text('Phiên tài khoản đã thay đổi.'))
          : Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.transition) ...[
                    Text(widget.item!['name'] as String),
                    DropdownButtonFormField<String>(
                      initialValue: decision,
                      isExpanded: true,
                      items: [
                        for (final s in decisions)
                          DropdownMenuItem(
                            value: s,
                            child: Text(courtTypeStates[s]!),
                          ),
                      ],
                      onChanged: locked
                          ? null
                          : (v) => setState(() => decision = v!),
                    ),
                    if (sync.user?.role == 'admin')
                      TextFormField(
                        key: const Key('court-type-reason'),
                        controller: reason,
                        enabled: !locked,
                        maxLength: 300,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Lý do xử lý',
                        ),
                        validator: (v) => (v?.trim().length ?? 0) < 5
                            ? 'Nhập ít nhất 5 ký tự'
                            : null,
                      ),
                  ] else ...[
                    TextFormField(
                      key: const Key('court-type-name'),
                      controller: name,
                      enabled: !locked,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Tên loại sân',
                      ),
                      validator: (v) => (v?.trim().length ?? 0) < 3
                          ? 'Nhập ít nhất 3 ký tự'
                          : null,
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: sport,
                      isExpanded: true,
                      items: [
                        for (final s in facilitySports)
                          DropdownMenuItem(value: s, child: Text(s)),
                      ],
                      onChanged: locked
                          ? null
                          : (v) => setState(() => sport = v!),
                    ),
                    TextFormField(
                      key: const Key('court-type-description'),
                      controller: description,
                      enabled: !locked,
                      maxLength: 1000,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Mô tả'),
                      validator: (v) => (v?.trim().length ?? 0) < 5
                          ? 'Nhập ít nhất 5 ký tự'
                          : null,
                    ),
                  ],
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  if (busy) const LinearProgressIndicator(),
                  FilledButton(
                    key: const Key('court-type-save'),
                    onPressed: busy ? null : save,
                    child: Text(
                      pending != null
                          ? 'Thử lại cùng yêu cầu'
                          : widget.transition
                          ? 'Xác nhận'
                          : 'Lưu nháp',
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}

class ServerAdminActivities extends StatefulWidget {
  const ServerAdminActivities({super.key, required this.session, this.onKind});
  final DemoSession session;
  final ValueChanged<int>? onKind;
  @override
  State<ServerAdminActivities> createState() => _AdminActivitiesState();
}

class _AdminActivitiesState extends State<ServerAdminActivities> {
  int page = 1;
  String search = '', kind = 'all', state = 'all';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: roleBar('Quản lý hoạt động'),
    body: ApiSnapshot(
      session: widget.session,
      role: 'admin',
      identity: '$page/$search/$kind/$state',
      scopes: const {'social', 'tournament', 'catalog'},
      load: () => widget.session.bookingSync!.api.engagementList(
        'admin/activities',
        page: page,
        search: search,
        filters: {'kind': kind, 'state': state},
      ),
      builder: (c, data, busy, error, reload) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (widget.onKind != null) roleKindPicker(5, widget.onKind),
            const Text(
              'Social và giải đấu từ máy chủ. Hoạt động hiện do chủ sân quản lý tại cơ sở đã duyệt; không có hàng chờ duyệt hoạt động riêng.',
            ),
            TextField(
              key: const Key('server-activity-search'),
              decoration: const InputDecoration(
                labelText: 'Tìm hoạt động hoặc cơ sở',
              ),
              onSubmitted: (v) => setState(() {
                search = v.trim();
                page = 1;
              }),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final e in const {
                  'all': 'Tất cả',
                  'social': 'Social',
                  'tournament': 'Giải đấu',
                }.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: kind == e.key,
                    onSelected: busy
                        ? null
                        : (_) => setState(() {
                            kind = e.key;
                            page = 1;
                          }),
                  ),
              ],
            ),
            DropdownButtonFormField<String>(
              initialValue: state,
              isExpanded: true,
              items: [
                for (final e in const {
                  'all': 'Mọi trạng thái',
                  'active': 'Đang bật',
                  'paused': 'Đã tắt',
                  'cancelled': 'Đã hủy',
                }.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      state = v!;
                      page = 1;
                    }),
            ),
            snapshotStatus(busy, error, reload),
            if (data != null && (data['items'] as List).isEmpty)
              const Text('Chưa có hoạt động phù hợp.'),
            for (final e
                in (data?['items'] as List? ?? []).cast<Map<String, dynamic>>())
              roleCard([
                Text(
                  e['title'] as String,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                Text(
                  '${e['kind'] == 'social' ? 'Social' : 'Giải đấu'} · ${e['venueName']} · ${e['sport']}',
                ),
                Text(e['description'] as String),
                Text(
                  '${roleActivityTime(e['start'] as String)} · ${e['minutes']} phút',
                ),
                Text(
                  'Sức chứa: ${e['capacity']} · Giá: ${bookingMoney(e['price'] as int)}',
                ),
                Text(
                  e['cancelledAt'] != null
                      ? 'Đã hủy'
                      : e['active'] == true
                      ? 'Đang bật'
                      : 'Đã tắt',
                ),
              ]),
            rolePages(
              page,
              data?['total'] as int? ?? 0,
              busy,
              (p) => setState(() => page = p),
            ),
          ],
        ),
      ),
    ),
  );
}

class ServerOwnerActivities extends StatefulWidget {
  const ServerOwnerActivities({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerOwnerActivities> createState() => _OwnerActivitiesState();
}

class _OwnerActivitiesState extends State<ServerOwnerActivities> {
  bool tournament = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('owner-activities-social'),
                  label: const Text('Social'),
                  selected: !tournament,
                  onSelected: (_) => setState(() => tournament = false),
                ),
                ChoiceChip(
                  key: const Key('owner-activities-tournament'),
                  label: const Text('Giải đấu'),
                  selected: tournament,
                  onSelected: (_) => setState(() => tournament = true),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: tournament
              ? ServerTournamentManager(session: widget.session)
              : ServerSocialManager(session: widget.session),
        ),
      ],
    ),
  );
}

class ServerRoleReviewCenter extends StatefulWidget {
  const ServerRoleReviewCenter({
    super.key,
    required this.session,
    this.embedded = false,
  });
  final DemoSession session;
  final bool embedded;
  @override
  State<ServerRoleReviewCenter> createState() => _RoleReviewCenterState();
}

class _RoleReviewCenterState extends State<ServerRoleReviewCenter> {
  String group = 'venues';
  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: DropdownButtonFormField<String>(
            key: const Key('server-review-group'),
            initialValue: group,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nhóm xử lý'),
            items: [
              for (final e in const {
                'venues': 'Hồ sơ cơ sở',
                'court-types': 'Loại sân',
                'groups': 'Hội nhóm',
                'posts': 'Bài viết cộng đồng',
                'tickets': 'Yêu cầu hỗ trợ',
              }.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => group = v!),
          ),
        ),
        Expanded(
          child: group == 'venues'
              ? ServerAdminReviewScreen(session: widget.session, embedded: true)
              : group == 'court-types'
              ? ServerCourtTypeDirectory(
                  session: widget.session,
                  initialState: 'pending',
                )
              : ServerEngagementScreen(
                  key: ValueKey('review-$group'),
                  session: widget.session,
                  admin: true,
                  resource: group,
                  initialState: group == 'groups'
                      ? 'pending'
                      : group == 'tickets'
                      ? 'open'
                      : 'all',
                ),
        ),
      ],
    );
    return widget.embedded
        ? body
        : Scaffold(appBar: roleBar('Trung tâm xử lý'), body: body);
  }
}

class ServerOwnerCustomers extends StatefulWidget {
  const ServerOwnerCustomers({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerOwnerCustomers> createState() => _OwnerCustomersState();
}

class _OwnerCustomersState extends State<ServerOwnerCustomers> {
  int page = 1;
  String search = '', filter = 'all';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: roleBar('Khách hàng'),
    body: ApiSnapshot(
      session: widget.session,
      role: 'owner',
      identity: '$page/$search/$filter',
      scopes: const {'bookings'},
      load: () => widget.session.bookingSync!.api.ownerCustomers(
        page: page,
        search: search,
        filter: filter,
      ),
      builder: (c, data, busy, error, reload) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const Text(
              'Khách đã đặt tại cơ sở của bạn. Liên hệ theo lịch gần nhất; số liệu tổng hợp trên máy chủ, gồm lịch đã hủy.',
            ),
            TextField(
              key: const Key('server-customer-search'),
              decoration: const InputDecoration(
                labelText: 'Tìm tên hoặc điện thoại',
              ),
              onSubmitted: (v) => setState(() {
                search = v.trim();
                page = 1;
              }),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final e in const {
                  'all': 'Tất cả',
                  'returning': 'Quay lại',
                  'new': 'Một lần đặt',
                }.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: filter == e.key,
                    onSelected: busy
                        ? null
                        : (_) => setState(() {
                            filter = e.key;
                            page = 1;
                          }),
                  ),
              ],
            ),
            snapshotStatus(busy, error, reload),
            if (data != null && (data['items'] as List).isEmpty)
              const Text('Chưa có khách hàng phù hợp.'),
            for (final x
                in (data?['items'] as List? ?? []).cast<Map<String, dynamic>>())
              roleCard([
                Text(
                  x['name'] as String,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(x['phone'] as String),
                Text(
                  '${x['bookings']} lượt đặt · ${x['activeBookings']} lịch chưa hủy · Gần nhất ${x['lastDate']}',
                ),
                Text(
                  'Đã thu ${bookingMoney(x['collected'] as int)} · Đã hoàn ${bookingMoney(x['refunded'] as int)}',
                ),
              ]),
            rolePages(
              page,
              data?['total'] as int? ?? 0,
              busy,
              (p) => setState(() => page = p),
            ),
          ],
        ),
      ),
    ),
  );
}
