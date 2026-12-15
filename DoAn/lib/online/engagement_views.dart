import 'realtime_sync.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../widgets/design.dart';
import 'booking_sync.dart';
import 'online_api.dart';

bool engagementGuid(String? value) => RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
).hasMatch(value ?? '');

AppBar _bar(String title) => AppBar(
  toolbarHeight: 104,
  title: Text(
    title,
    maxLines: 2,
    softWrap: true,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
  ),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
Widget _card(List<Widget> children) => Card(
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);
String _error(Object e) => e is OnlineFailure
    ? e.message
    : 'Chưa nhận được kết quả. Thử lại cùng yêu cầu.';
String _label(Object? value) =>
    const {
      'all': 'Tất cả',
      'open': 'Đang mở',
      'closed': 'Đã đóng',
      'visible': 'Hiển thị',
      'hidden': 'Đã ẩn',
      'pending': 'Chờ duyệt',
      'approved': 'Đã duyệt',
      'suspended': 'Tạm ngưng',
      'rejected': 'Từ chối',
      'none': 'Chưa tham gia',
      'customer': 'Khách hàng',
      'owner': 'Chủ sân',
      'employee': 'Nhân viên',
      'admin': 'Quản trị viên',
      'booking': 'Lịch đặt sân',
      'social': 'Vé giao lưu',
      'tournament': 'Vé giải đấu',
    }[value] ??
    '$value';
String _vnTime(Object? value) {
  final d = DateTime.tryParse('$value')?.toUtc().add(const Duration(hours: 7));
  if (d == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

Future<bool> _confirm(BuildContext context, String title) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Ở lại'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ) ==
    true;

/// Every response belongs to the actor AND login epoch that opened this route.
mixin _EngagementState<T extends StatefulWidget> on State<T> {
  LiveRefreshBinding? _live;
  DemoSession get session;
  late final BookingSync sync = session.bookingSync!;
  late final String? actor = sync.user?.id;
  late final int epoch = sync.sessionEpoch;
  Timer? timer;
  bool get same => actor == sync.user?.id && epoch == sync.sessionEpoch;
  bool get authenticated => same && actor != null;
  bool get admin => authenticated && sync.user?.role == 'admin';
  bool get busy;
  Future<void> load();
  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      sync.realtime,
      active: () =>
          mounted && authenticated && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'engagement'},
    );
    // Capture before the first asynchronous operation.
    actor;
    epoch;
    sync.addListener(changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && same) unawaited(load());
    });
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (mounted && same && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(load());
      }
    });
  }

  void failure(Object e) {
    if (same && e is OnlineFailure && e.status == 401) sync.clear();
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    sync.removeListener(changed);
    super.dispose();
  }
}

/// One independent library for reviews, forum groups/posts and private support.
class ServerEngagementScreen extends StatefulWidget {
  const ServerEngagementScreen({
    super.key,
    required this.session,
    this.resource = 'posts',
    this.initialState = 'all',
    this.admin = false,
    this.venueId,
    this.groupId = 'public',
    this.discovery = const {},
    this.utility,
    this.onSelect,
    this.login,
    this.canPost = true,
    this.managementKind,
    this.onManagementKind,
  });
  final DemoSession session;
  final String resource, groupId, initialState;
  final bool admin;
  final String? venueId;
  final Map<String, WidgetBuilder> discovery;
  final WidgetBuilder? utility;
  final ValueChanged<Map<String, dynamic>>? onSelect;
  final WidgetBuilder? login;
  final bool canPost;
  final int? managementKind;
  final ValueChanged<int>? onManagementKind;
  @override
  State<ServerEngagementScreen> createState() => _ServerEngagementScreenState();
}

class _ServerEngagementScreenState extends State<ServerEngagementScreen>
    with _EngagementState<ServerEngagementScreen> {
  @override
  DemoSession get session => widget.session;
  final search = TextEditingController();
  int page = 1, total = 0;
  @override
  bool busy = false;
  bool mine = false;
  late String state = widget.initialState;
  String? error;
  List<Map<String, dynamic>> items = [];
  Map<String, dynamic> summary = {};
  bool get memberList =>
      widget.resource.startsWith('groups/') &&
      widget.resource.endsWith('/members');
  bool get allowed =>
      same &&
      (!memberList || authenticated) &&
      (!widget.admin || admin) &&
      (!['tickets', 'own-reviews', 'reviewable'].contains(widget.resource) ||
          authenticated);
  Future<void> login() async {
    if (widget.login == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: widget.login!),
    );
    if (!mounted || sync.user == null) return;
    await Navigator.pushReplacement<void, void>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerEngagementScreen(
          key: UniqueKey(),
          session: session,
          resource: widget.resource,
          admin: widget.admin,
          venueId: widget.venueId,
          groupId: widget.groupId,
          discovery: widget.discovery,
          utility: widget.utility,
          onSelect: widget.onSelect,
          login: widget.login,
          canPost: widget.canPost,
          managementKind: widget.managementKind,
          onManagementKind: widget.onManagementKind,
        ),
      ),
    );
  }

  String get path =>
      '${widget.admin && widget.resource != 'tickets' ? 'admin/' : ''}${widget.resource}';
  String get title => memberList
      ? 'Thành viên nhóm'
      : '${widget.admin ? 'Quản trị · ' : ''}${const {'posts': 'Diễn đàn', 'groups': 'Hội nhóm', 'reviews': 'Đánh giá sân', 'own-reviews': 'Đánh giá của tôi', 'reviewable': 'Lịch có thể đánh giá', 'tickets': 'Yêu cầu hỗ trợ'}[widget.resource] ?? widget.resource}';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Future<void> load() async {
    if (busy || !allowed) return;
    setState(() => busy = true);
    try {
      final result = await sync.api.engagementList(
        path,
        page: page,
        search: search.text.trim(),
        filters: {
          if (widget.resource == 'reviews' && !widget.admin)
            'venue': sync.serverVenueId(widget.venueId ?? ''),
          if (widget.resource == 'posts' && !widget.admin) ...{
            'group': widget.groupId,
            'mine': '$mine',
          },
          if (widget.resource == 'groups' && !widget.admin) 'mine': '$mine',
          if (widget.admin || widget.resource == 'tickets' || memberList)
            'state': state,
        },
      );
      if (!mounted || !same) return;
      setState(() {
        items = (result['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        total = result['total'] as int;
        summary = result;
        error = null;
      });
    } catch (e) {
      failure(e);
      if (mounted && same) {
        setState(() {
          error = _error(e);
          items = [];
          summary = {};
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> visit(Widget screen) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted && same) await load();
  }

  Future<void> form(
    String kind, {
    Map<String, dynamic>? item,
    String? action,
  }) async {
    if (!authenticated || busy) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerEngagementForm(
          session: session,
          kind: kind,
          item: item,
          groupId: widget.groupId,
          action: action,
        ),
      ),
    );
    if (mounted && same) await load();
  }

  Widget row(Map<String, dynamic> i) {
    final id = i['id'] as String;
    final resource = widget.resource;
    if (memberList) {
      return _card([
        Text(i['name'] as String? ?? ''),
        Text(_label(i['state'])),
        if (i['isOwner'] == true) const Text('Chủ nhóm'),
        if (i['state'] == 'pending' &&
            i['isOwner'] != true &&
            i['canReview'] != false)
          OutlinedButton(
            onPressed: busy
                ? null
                : () => form(
                    'member-review',
                    item: i,
                    action: '${widget.resource}/$id/review',
                  ),
            child: const Text('Duyệt yêu cầu'),
          ),
        if (i['state'] == 'approved' &&
            i['isOwner'] != true &&
            i['canRemove'] != false)
          OutlinedButton(
            onPressed: busy
                ? null
                : () => form(
                    'member-remove',
                    item: i,
                    action: '${widget.resource}/$id/remove',
                  ),
            child: const Text('Xóa thành viên'),
          ),
      ]);
    }
    if (resource == 'tickets') {
      return _card([
        Text(
          i['subject'] as String? ?? '',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(i['closed'] == true ? 'Đã đóng' : 'Đang mở'),
        if (widget.admin)
          Text(
            '${i['requesterName'] ?? ''} · ${_label(i['requesterRole'] ?? '')}',
          ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () => visit(ServerSupportDetail(session: session, id: id)),
          child: const Text('Xem yêu cầu'),
        ),
      ]);
    }
    if (resource == 'reviewable') {
      return _card([
        Text(i['venueName'] as String? ?? ''),
        Text('${_vnTime(i['start'])} – ${_vnTime(i['end'])}'),
        FilledButton(
          onPressed: busy
              ? null
              : () {
                  if (widget.onSelect != null) {
                    widget.onSelect!(i);
                  } else {
                    form('review', item: i);
                  }
                },
          child: const Text('Đánh giá lịch này'),
        ),
      ]);
    }
    if (resource == 'groups') {
      return _card([
        Text(
          i['name'] as String? ?? '',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        Text(i['description'] as String? ?? ''),
        Text(
          '${i['members']} / ${i['capacity']} thành viên · ${_label(i['state'])}',
        ),
        if (i['reason'] is String && (i['reason'] as String).isNotEmpty)
          Text('Phản hồi kiểm duyệt: ${i['reason']}'),
        if (!widget.admin)
          OutlinedButton(
            onPressed: busy
                ? null
                : () => visit(
                    ServerEngagementScreen(
                      session: session,
                      groupId: id,
                      login: widget.login,
                      canPost: i['joined'] == true && i['state'] == 'approved',
                    ),
                  ),
            child: const Text('Bài viết của nhóm'),
          ),
        if (i['membershipState'] == 'pending')
          const Text('Đang chờ duyệt · chưa được đăng bài'),
        if (i['canManageMembers'] == true)
          OutlinedButton(
            onPressed: busy
                ? null
                : () => visit(
                    ServerEngagementScreen(
                      session: session,
                      resource: 'groups/$id/members',
                    ),
                  ),
            child: const Text('Quản lý thành viên'),
          ),
        if (!widget.admin &&
            (i['canJoin'] == true ||
                i['joined'] == true ||
                i['membershipState'] == 'pending'))
          OutlinedButton(
            onPressed: busy ? null : () => form('membership', item: i),
            child: Text(
              i['membershipState'] == 'pending'
                  ? 'Rút yêu cầu'
                  : i['joined'] == true
                  ? 'Rời nhóm'
                  : 'Tham gia nhóm',
            ),
          ),
        if (!widget.admin && i['canManage'] == true)
          OutlinedButton(
            onPressed: busy ? null : () => form('group', item: i),
            child: const Text('Sửa nhóm'),
          ),
        if (widget.admin)
          OutlinedButton(
            onPressed: busy ? null : () => form('group-review', item: i),
            child: const Text('Duyệt nhóm'),
          ),
      ]);
    }
    return _card([
      Text(
        resource == 'posts'
            ? '${i['authorName']} · ${i['groupName']}'
            : '${i['venueName']} · ${i['authorName']} · ${i['stars']} / 5',
      ),
      Text(i['message'] as String? ?? ''),
      Text(_vnTime(i['createdAt'])),
      if (i['deleted'] == true) const Text('Đã xoá khỏi diễn đàn'),
      if (i['hidden'] == true) const Text('Đã ẩn'),
      if (i['reason'] is String && (i['reason'] as String).isNotEmpty)
        Text('Phản hồi kiểm duyệt: ${i['reason']}'),
      if (widget.admin && i['deleted'] != true)
        OutlinedButton(
          onPressed: busy
              ? null
              : () => form(
                  'moderate',
                  item: i,
                  action: '${widget.resource}/$id/moderate',
                ),
          child: Text(i['hidden'] == true ? 'Hiện lại' : 'Ẩn nội dung'),
        ),
      if (!widget.admin && resource == 'posts' && i['canEdit'] == true)
        OutlinedButton(
          onPressed: busy ? null : () => form('post', item: i),
          child: const Text('Sửa bài'),
        ),
      if (!widget.admin && resource == 'posts' && i['canDelete'] == true)
        OutlinedButton(
          onPressed: busy ? null : () => form('delete', item: i),
          child: const Text('Xóa bài'),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _bar(title),
    body: !allowed
        ? Center(
            child: widget.login != null
                ? FilledButton(
                    onPressed: login,
                    child: const Text('Đăng nhập để tiếp tục'),
                  )
                : const Text(
                    'Phiên truy cập đã thay đổi hoặc cần đăng nhập đúng vai trò.',
                  ),
          )
        : RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.managementKind != null)
                  DropdownButtonFormField<int>(
                    initialValue: widget.managementKind,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Loại quản lý',
                    ),
                    items:
                        const {
                              0: 'Quản lý sân',
                              1: 'Quản lý chủ sân',
                              2: 'Quản lý người dùng',
                              3: 'Quản lý đánh giá',
                              4: 'Quản lý loại sân',
                              5: 'Quản lý hoạt động',
                              6: 'Quản lý hội nhóm',
                              7: 'Yêu cầu hỗ trợ',
                              8: 'Kiểm duyệt bài viết',
                            }.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                            )
                            .toList(),
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v != null) widget.onManagementKind?.call(v);
                          },
                  ),
                if (!authenticated && widget.login != null)
                  FilledButton(
                    onPressed: login,
                    child: const Text('Đăng nhập để tham gia'),
                  ),
                if (widget.resource == 'posts') ...[
                  for (final link in widget.discovery.entries)
                    OutlinedButton(
                      onPressed: busy ? null : () => visit(link.value(context)),
                      child: Text(link.key),
                    ),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => visit(
                            ServerEngagementScreen(
                              session: session,
                              resource: 'groups',
                              login: widget.login,
                              admin: widget.admin,
                            ),
                          ),
                    child: const Text('Hội nhóm'),
                  ),
                  if (widget.utility != null)
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => visit(widget.utility!(context)),
                      child: const Text('Chia chi phí · trên thiết bị'),
                    ),
                ],
                if (widget.resource == 'reviews' && !widget.admin) ...[
                  Text(
                    '${summary['average'] ?? 'Chưa có điểm'} / 5 · ${summary['count'] ?? 0} đánh giá',
                  ),
                  if (authenticated) ...[
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => visit(
                              ServerEngagementScreen(
                                session: session,
                                resource: 'own-reviews',
                              ),
                            ),
                      child: const Text('Đánh giá của tôi'),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => visit(ServerReviewForm(session: session)),
                      child: const Text('Viết đánh giá'),
                    ),
                  ],
                ],
                if (authenticated &&
                    !widget.admin &&
                    ['posts', 'groups', 'tickets'].contains(widget.resource) &&
                    (widget.resource != 'groups' ||
                        ['customer', 'owner'].contains(sync.user?.role)) &&
                    (widget.resource != 'posts' || widget.canPost))
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => widget.resource == 'tickets'
                              ? visit(ServerSupportForm(session: session))
                              : form(
                                  widget.resource == 'posts' ? 'post' : 'group',
                                ),
                    child: Text(
                      const {
                        'posts': 'Viết bài',
                        'groups': 'Tạo nhóm',
                        'tickets': 'Tạo yêu cầu',
                      }[widget.resource]!,
                    ),
                  ),
                if (widget.resource == 'tickets')
                  const Text(
                    'Yêu cầu hỗ trợ riêng tư. Đóng hoặc mở lại yêu cầu không chuyển tiền.',
                  ),
                if (!memberList &&
                    ![
                      'reviewable',
                      'own-reviews',
                      'tickets',
                    ].contains(widget.resource))
                  TextField(
                    key: const Key('engagement-search'),
                    controller: search,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Tìm kiếm'),
                    onSubmitted: (_) {
                      page = 1;
                      load();
                    },
                  ),
                if (widget.admin || widget.resource == 'tickets' || memberList)
                  DropdownButtonFormField<String>(
                    key: ValueKey('state-$state'),
                    initialValue: state,
                    isExpanded: true,
                    items:
                        (memberList
                                ? ['all', 'pending', 'approved']
                                : widget.resource == 'tickets'
                                ? ['all', 'open', 'closed']
                                : widget.resource == 'groups'
                                ? [
                                    'all',
                                    'pending',
                                    'approved',
                                    'suspended',
                                    'rejected',
                                  ]
                                : ['all', 'visible', 'hidden'])
                            .map(
                              (v) => DropdownMenuItem(
                                value: v,
                                child: Text(_label(v)),
                              ),
                            )
                            .toList(),
                    onChanged: busy
                        ? null
                        : (v) {
                            setState(() {
                              state = v!;
                              page = 1;
                            });
                            load();
                          },
                  ),
                if (!widget.admin &&
                    authenticated &&
                    ['posts', 'groups'].contains(widget.resource))
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      widget.resource == 'posts'
                          ? 'Bài của tôi'
                          : 'Nhóm của tôi',
                    ),
                    value: mine,
                    onChanged: busy
                        ? null
                        : (v) {
                            setState(() {
                              mine = v;
                              page = 1;
                            });
                            load();
                          },
                  ),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(error!, key: const Key('engagement-error')),
                OutlinedButton(
                  onPressed: busy ? null : load,
                  child: const Text('Tải lại'),
                ),
                if (items.isEmpty && !busy && error == null)
                  const Text('Chưa có nội dung.'),
                ...items.map(row),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: busy || page == 1
                          ? null
                          : () {
                              page--;
                              load();
                            },
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Flexible(
                      child: Text(
                        'Trang $page / ${((total + 19) ~/ 20).clamp(1, 999999)} · $total mục',
                      ),
                    ),
                    IconButton(
                      onPressed: busy || page * 20 >= total
                          ? null
                          : () {
                              page++;
                              load();
                            },
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            ),
          ),
  );
}

class ServerReviewForm extends StatelessWidget {
  const ServerReviewForm({super.key, required this.session, this.bookingId});
  final DemoSession session;
  final String? bookingId;
  @override
  Widget build(BuildContext context) =>
      ServerEngagementScreen(session: session, resource: 'reviewable');
}

class ServerSupportForm extends StatelessWidget {
  const ServerSupportForm({
    super.key,
    required this.session,
    this.referenceKind = 'none',
    this.referenceId,
  });
  final DemoSession session;
  final String referenceKind;
  final String? referenceId;
  @override
  Widget build(BuildContext context) => ServerEngagementForm(
    session: session,
    kind: 'ticket',
    referenceKind: referenceKind,
    referenceId: referenceId,
  );
}

class ServerEngagementForm extends StatefulWidget {
  const ServerEngagementForm({
    super.key,
    required this.session,
    required this.kind,
    this.item,
    this.groupId = 'public',
    this.action,
    this.referenceKind = 'none',
    this.referenceId,
  });
  final DemoSession session;
  final String kind, groupId, referenceKind;
  final String? action, referenceId;
  final Map<String, dynamic>? item;
  @override
  State<ServerEngagementForm> createState() => _ServerEngagementFormState();
}

class _ServerEngagementFormState extends State<ServerEngagementForm>
    with _EngagementState<ServerEngagementForm> {
  @override
  DemoSession get session => widget.session;
  late final message = TextEditingController(
    text: ['post', 'group'].contains(widget.kind)
        ? (widget.item?[widget.kind == 'group' ? 'description' : 'message']
                  as String? ??
              '')
        : '',
  );
  late final name = TextEditingController(
    text: widget.kind == 'group' ? (widget.item?['name'] as String? ?? '') : '',
  );
  late final capacity = TextEditingController(
    text: '${widget.item?['capacity'] ?? 20}',
  );
  int stars = 5;
  String decision = 'approved';
  @override
  bool busy = false;
  bool dirty = false, stale = false, done = false, confirming = false;
  late bool requiresApproval = widget.item?['requiresApproval'] == true;
  bool approve = true;
  String? error, pendingPath, pendingMethod;
  Map<String, Object?>? pending;
  bool get frozen => pending != null;
  bool get allowed =>
      authenticated &&
      (widget.kind != 'group' ||
          ['customer', 'owner'].contains(sync.user?.role)) &&
      (!['moderate', 'group-review'].contains(widget.kind) || admin);
  @override
  Future<void> load() async {} // Forms never overwrite an in-progress draft.
  @override
  void dispose() {
    message.dispose();
    name.dispose();
    capacity.dispose();
    super.dispose();
  }

  String? validate() {
    final m = message.text.trim(), n = name.text.trim(), k = widget.kind;
    if ([
      'moderate',
      'group-review',
      'ticket-state',
      'member-review',
      'member-remove',
    ].contains(k)) {
      if (m.length < 5 || m.length > 300) {
        return 'Ghi rõ lý do từ 5 đến 300 ký tự.';
      }
    } else if (['post', 'review', 'ticket'].contains(k)) {
      if (m.length < 10 || m.length > 1000) {
        return 'Nội dung từ 10 đến 1000 ký tự.';
      }
    } else if (k == 'reply' && (m.isEmpty || m.length > 2000)) {
      return 'Trả lời từ 1 đến 2000 ký tự.';
    }
    if (k == 'ticket' && (n.isEmpty || n.length > 80)) {
      return 'Tiêu đề từ 1 đến 80 ký tự.';
    }
    if (k == 'group') {
      if (n.isEmpty || n.length > 80) return 'Tên nhóm từ 1 đến 80 ký tự.';
      if (m.length < 10 || m.length > 1000) {
        return 'Mô tả nhóm từ 10 đến 1000 ký tự.';
      }
      final c = int.tryParse(capacity.text.trim());
      if (c == null || c < 2 || c > 500) return 'Sức chứa từ 2 đến 500 người.';
    }
    if (k == 'ticket' &&
        (widget.referenceKind != 'none' &&
            !engagementGuid(widget.referenceId))) {
      return 'Mã tham chiếu máy chủ không hợp lệ. Quay lại danh sách đặt lịch.';
    }
    if (k == 'review' && !engagementGuid(widget.item?['id'] as String?)) {
      return 'Chọn lịch có thể đánh giá từ máy chủ.';
    }
    return null;
  }

  void freeze() {
    final item = widget.item, k = widget.kind, id = item?['id'];
    final body = <String, Object?>{
      'requestId': const Uuid().v4(),
      if (item != null && k != 'review') 'revision': item['revision'],
    };
    pendingMethod = 'POST';
    switch (k) {
      case 'post':
        pendingPath = id == null ? 'posts' : 'posts/$id';
        pendingMethod = id == null ? 'POST' : 'PUT';
        body.addAll({
          'groupId': item?['groupId'] ?? widget.groupId,
          'message': message.text.trim(),
        });
      case 'group':
        pendingPath = id == null ? 'groups' : 'groups/$id';
        pendingMethod = id == null ? 'POST' : 'PUT';
        body.addAll({
          'name': name.text.trim(),
          'description': message.text.trim(),
          'capacity': int.parse(capacity.text.trim()),
          'requiresApproval': requiresApproval,
        });
      case 'review':
        pendingPath = 'reviews';
        body.addAll({
          'bookingId': id,
          'stars': stars,
          'message': message.text.trim(),
        });
      case 'ticket':
        pendingPath = 'tickets';
        body.addAll({
          'subject': name.text.trim(),
          'message': message.text.trim(),
          'referenceKind': widget.referenceKind,
          'referenceId': widget.referenceKind == 'none'
              ? null
              : widget.referenceId,
        });
      case 'reply':
        pendingPath = 'tickets/$id/messages';
        body['message'] = message.text.trim();
      case 'ticket-state':
        pendingPath = 'tickets/$id/state';
        body.addAll({
          'closed': item!['closed'] != true,
          'note': message.text.trim(),
        });
      case 'membership':
        pendingPath = 'groups/$id/membership';
        body['joined'] =
            item!['joined'] != true && item['membershipState'] != 'pending';
      case 'delete':
        pendingPath = 'posts/$id/delete';
      case 'moderate':
        pendingPath = 'admin/${widget.action}';
        body.addAll({
          'hidden': item!['hidden'] != true,
          'reason': message.text.trim(),
        });
      case 'member-review':
        pendingPath = widget.action;
        body.addAll({'approve': approve, 'note': message.text.trim()});
      case 'member-remove':
        pendingPath = widget.action;
        body['note'] = message.text.trim();
      case 'group-review':
        pendingPath = 'admin/groups/$id/review';
        body.addAll({'state': decision, 'reason': message.text.trim()});
    }
    pending = Map.unmodifiable(body);
  }

  Future<void> submit() async {
    if (busy || confirming || stale || !allowed) return;
    if (!frozen) {
      final problem = validate();
      if (problem != null) {
        setState(() => error = problem);
        return;
      }
      setState(() => confirming = true);
      final yes =
          ![
            'delete',
            'moderate',
            'group-review',
            'member-review',
            'member-remove',
            'ticket-state',
            'membership',
          ].contains(widget.kind) ||
          await _confirm(context, 'Gửi thay đổi?');
      if (!mounted) return;
      setState(() => confirming = false);
      if (!yes || !allowed) return;
      freeze();
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.api.engagementWrite(pendingMethod!, pendingPath!, pending!);
      if (!mounted || !same) return;
      done = true;
      if (widget.kind == 'review' ||
          widget.kind == 'moderate' && widget.action!.startsWith('reviews/')) {
        // Ratings refresh independently; a failed read must never resubmit a successful write.
        unawaited(
          sync.refreshEngagementRatings().catchError((Object e) {
            failure(e);
          }),
        );
      }
      Navigator.pop(context);
    } catch (e) {
      failure(e);
      if (mounted && same) {
        setState(() {
          error = _error(e);
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            stale = [403, 404, 409].contains(e.status);
            if (stale) {
              error = '$error Quay lại và tải lại dữ liệu trước khi sửa tiếp.';
            }
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> back() async {
    if (busy || confirming) return;
    if ((!dirty && !frozen) ||
        await _confirm(
          context,
          frozen
              ? 'Kết quả chưa rõ. Rời trang và kiểm tra lại danh sách trước khi tạo yêu cầu khác?'
              : 'Bỏ nội dung đang soạn?',
        )) {
      if (mounted) {
        setState(() => done = true);
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind, disabled = busy || confirming || frozen || stale;
    return PopScope(
      canPop: done || !busy && !dirty && !frozen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Scaffold(
        appBar: _bar(
          const {
                'post': 'Soạn bài viết',
                'group': 'Thông tin nhóm',
                'review': 'Viết đánh giá',
                'ticket': 'Tạo yêu cầu hỗ trợ',
                'reply': 'Trả lời yêu cầu',
                'ticket-state': 'Đóng / mở lại yêu cầu',
                'membership': 'Thay đổi thành viên',
                'delete': 'Xóa bài viết',
                'moderate': 'Kiểm duyệt nội dung',
                'group-review': 'Duyệt hội nhóm',
                'member-review': 'Duyệt thành viên',
                'member-remove': 'Xóa thành viên',
              }[k] ??
              k,
        ),
        body: !allowed
            ? const Center(child: Text('Cần đăng nhập lại đúng tài khoản.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.item?['venueName'] != null)
                    Text(widget.item!['venueName'] as String),
                  if (k == 'ticket')
                    Text(
                      widget.referenceKind == 'none'
                          ? 'Hỗ trợ riêng tư · không chuyển tiền tự động'
                          : 'Tham chiếu ${_label(widget.referenceKind)}: ${widget.referenceId}',
                    ),
                  if (['ticket', 'group'].contains(k))
                    TextField(
                      key: const Key('engagement-name'),
                      controller: name,
                      maxLength: 80,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      enabled: !disabled,
                      onChanged: (_) => setState(() => dirty = true),
                      decoration: InputDecoration(
                        labelText: k == 'ticket' ? 'Tiêu đề' : 'Tên nhóm',
                      ),
                    ),
                  if (k == 'group')
                    TextField(
                      key: const Key('engagement-capacity'),
                      controller: capacity,
                      enabled: !disabled,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() => dirty = true),
                      decoration: const InputDecoration(labelText: 'Sức chứa'),
                    ),
                  if (k == 'group')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Duyệt yêu cầu tham gia'),
                      value: requiresApproval,
                      onChanged: disabled
                          ? null
                          : (v) => setState(() {
                              requiresApproval = v;
                              dirty = true;
                            }),
                    ),
                  if (k == 'member-review')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Chấp thuận thành viên'),
                      value: approve,
                      onChanged: disabled
                          ? null
                          : (v) => setState(() {
                              approve = v;
                              dirty = true;
                            }),
                    ),
                  if (k == 'review')
                    DropdownButtonFormField<int>(
                      initialValue: stars,
                      isExpanded: true,
                      items: [1, 2, 3, 4, 5]
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text('$s sao'),
                            ),
                          )
                          .toList(),
                      onChanged: disabled
                          ? null
                          : (v) => setState(() {
                              stars = v!;
                              dirty = true;
                            }),
                    ),
                  if (k == 'group-review')
                    DropdownButtonFormField<String>(
                      initialValue: decision,
                      isExpanded: true,
                      items: ['approved', 'suspended', 'rejected']
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(_label(s)),
                            ),
                          )
                          .toList(),
                      onChanged: disabled
                          ? null
                          : (v) => setState(() {
                              decision = v!;
                              dirty = true;
                            }),
                    ),
                  if (!['delete', 'membership'].contains(k))
                    TextField(
                      key: const Key('engagement-message'),
                      controller: message,
                      maxLength:
                          [
                            'moderate',
                            'group-review',
                            'ticket-state',
                            'member-review',
                            'member-remove',
                          ].contains(k)
                          ? 300
                          : k == 'reply'
                          ? 2000
                          : 1000,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      enabled: !disabled,
                      minLines: 3,
                      maxLines: 8,
                      onChanged: (_) => setState(() => dirty = true),
                      decoration: InputDecoration(
                        labelText:
                            [
                              'moderate',
                              'group-review',
                              'ticket-state',
                              'member-review',
                              'member-remove',
                            ].contains(k)
                            ? 'Lý do (5–300 ký tự)'
                            : 'Nội dung',
                      ),
                    ),
                  if (k == 'delete')
                    const Text('Xác nhận xóa bài viết này khỏi diễn đàn.'),
                  if (k == 'membership')
                    Text(
                      widget.item?['membershipState'] == 'pending'
                          ? 'Xác nhận rút yêu cầu đang chờ.'
                          : widget.item?['joined'] == true
                          ? 'Xác nhận rời nhóm.'
                          : 'Xác nhận tham gia nhóm.',
                    ),
                  if (frozen)
                    const Text(
                      'Đang giữ nguyên yêu cầu. Thử lại sẽ dùng cùng mã và nội dung.',
                    ),
                  if (stale)
                    const Text(
                      'Dữ liệu đã thay đổi. Quay lại danh sách và tải lại.',
                    ),
                  if (error != null)
                    Text(error!, key: const Key('engagement-error')),
                  if (busy) const LinearProgressIndicator(),
                  FilledButton(
                    key: const Key('engagement-submit'),
                    onPressed: busy || confirming || stale ? null : submit,
                    child: Text(frozen ? 'Thử lại cùng yêu cầu' : 'Gửi'),
                  ),
                ],
              ),
      ),
    );
  }
}

class ServerSupportDetail extends StatefulWidget {
  const ServerSupportDetail({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<ServerSupportDetail> createState() => _ServerSupportDetailState();
}

class _ServerSupportDetailState extends State<ServerSupportDetail>
    with _EngagementState<ServerSupportDetail> {
  @override
  DemoSession get session => widget.session;
  Map<String, dynamic>? item;
  List<Map<String, dynamic>> messages = [];
  int messagePage = 1, messagesTotal = 0;
  @override
  bool busy = false;
  String? error;
  @override
  Future<void> load() async {
    if (busy || !authenticated) return;
    setState(() => busy = true);
    try {
      final result = await sync.api.engagementTicket(widget.id);
      if (!mounted || !same) return;
      final nextMessages = await sync.api.engagementList(
        'tickets/${widget.id}/messages',
        page: messagePage,
      );
      if (mounted && same) {
        setState(() {
          item = result;
          error = null;
          messages = (nextMessages['items'] as List)
              .map((m) => Map<String, dynamic>.from(m as Map))
              .toList();
          messagesTotal = nextMessages['total'] as int;
        });
      }
    } catch (e) {
      failure(e);
      if (mounted && same) {
        setState(() {
          item = null;
          error = _error(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> form(String kind) async {
    if (busy || !authenticated || item == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ServerEngagementForm(
          session: session,
          kind: kind,
          item: Map.of(item!),
        ),
      ),
    );
    if (mounted && same) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _bar('Chi tiết hỗ trợ'),
    body: !authenticated
        ? const Center(child: Text('Phiên truy cập đã thay đổi.'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null) Text(error!),
              OutlinedButton(
                onPressed: busy ? null : load,
                child: const Text('Tải lại'),
              ),
              if (item case final i?) ...[
                Text(
                  i['subject'] as String? ?? '',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(i['message'] as String? ?? ''),
                Text(i['closed'] == true ? 'Đã đóng' : 'Đang mở'),
                if (i['stateNote'] is String) Text(i['stateNote'] as String),
                Text(
                  'Tham chiếu: ${i['referenceKind'] == 'none' ? 'Không có' : _label(i['referenceKind'])} ${i['referenceLabel'] ?? i['referenceId'] ?? ''}',
                ),
                if (admin)
                  Text(
                    '${i['requesterName'] ?? ''} · ${_label(i['requesterRole'] ?? '')}',
                  ),
                const Text('Hỗ trợ không tự động hoàn tiền hoặc chuyển tiền.'),
                for (final m in messages)
                  _card([
                    Text('${m['authorName']} · ${_vnTime(m['createdAt'])}'),
                    Text(m['message'] as String),
                  ]),
                Row(
                  children: [
                    IconButton(
                      onPressed: busy || messagePage == 1
                          ? null
                          : () {
                              messagePage--;
                              load();
                            },
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        'Tin nhắn · trang $messagePage · $messagesTotal mục',
                      ),
                    ),
                    IconButton(
                      onPressed: busy || messagePage * 20 >= messagesTotal
                          ? null
                          : () {
                              messagePage++;
                              load();
                            },
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                if (i['canReply'] == true)
                  FilledButton(
                    onPressed: busy ? null : () => form('reply'),
                    child: const Text('Trả lời'),
                  ),
                if (i['canClose'] == true)
                  OutlinedButton(
                    onPressed: busy ? null : () => form('ticket-state'),
                    child: Text(
                      i['closed'] == true ? 'Mở lại yêu cầu' : 'Đóng yêu cầu',
                    ),
                  ),
              ],
            ],
          ),
  );
}
