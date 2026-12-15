import 'review_views.dart';
import 'media_views.dart';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import '../venues/venue_catalog.dart';
import 'online_api.dart';
import 'booking_sync.dart';
import 'synced_booking_views.dart';
import 'cancellation_views.dart';

AppBar _bar(String title) => AppBar(
  title: Text(title),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
String _message(Object e) => e is OnlineFailure
    ? e.message
    : 'Chưa nhận được kết quả. Hãy cập nhật danh sách trước khi tạo mới.';
String? _required(String? v, int min, int max) =>
    (v?.trim().length ?? 0) < min || (v?.trim().length ?? 0) > max
    ? 'Nhập từ $min đến $max ký tự'
    : null;
String? _price(String? v) {
  final n = int.tryParse(v ?? '');
  return n == null || n < 10000 || n > 1000000 || n % 1000 != 0
      ? 'Giá từ 10.000–1.000.000đ, bội số 1.000'
      : null;
}

Widget _card(List<Widget> children) => Card(
  color: Colors.white,
  margin: const EdgeInsets.only(bottom: 12),
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

class ServerVenueDirectory extends StatefulWidget {
  const ServerVenueDirectory({
    super.key,
    required this.session,
    this.embedded = false,
    this.prices = false,
    this.blocks = false,
  });
  final DemoSession session;
  final bool embedded, prices, blocks;
  @override
  State<ServerVenueDirectory> createState() => _ServerVenueDirectoryState();
}

class _ServerVenueDirectoryState extends State<ServerVenueDirectory> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    final title = widget.prices
        ? 'Bảng giá'
        : widget.blocks
        ? 'Lịch sân'
        : 'Sân của tôi';
    return BookingSyncBoundary(
      sync: sync,
      child: AnimatedBuilder(
        animation: widget.session,
        builder: (context, _) {
          final permitted =
              sync.user?.owner == true && widget.session.role == DemoRole.owner;
          final body = !permitted
              ? const Center(
                  child: Text('Vui lòng đăng nhập chủ sân để quản lý cơ sở.'),
                )
              : RefreshIndicator(
                  onRefresh: () => sync.refresh(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (widget.embedded)
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      BookingSyncStatus(sync: sync),
                      TextField(
                        key: const Key('server-venue-search'),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'Tìm cơ sở',
                        ),
                        onChanged: (v) => setState(() => query = v),
                      ),
                      const SizedBox(height: 12),
                      if (!widget.prices && !widget.blocks)
                        FilledButton.icon(
                          key: const Key('server-add-venue'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ServerVenueEditor(session: widget.session),
                            ),
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Thêm cơ sở'),
                        ),
                      if (sync.managedVenues.isEmpty && !sync.busy)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('Bạn chưa có cơ sở trên máy chủ.'),
                        ),
                      for (final v in sync.managedVenues.where(
                        (v) => '${v.name} ${v.address}'.toLowerCase().contains(
                          query.toLowerCase(),
                        ),
                      ))
                        _card([
                          Text(
                            v.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            v.address.isEmpty
                                ? 'Chưa bổ sung địa chỉ'
                                : v.address,
                          ),
                          Text(
                            '${v.sport} · ${v.courts.length} sân con · ${v.openHour}:00–${v.closeHour}:00',
                          ),
                          Text(
                            'Hồ sơ: ${reviewStateLabel(v.reviewState)}${v.adminSuspended ? ' · Admin tạm khóa' : ''}',
                          ),
                          Text(
                            v.active && v.hasPublished && !v.adminSuspended
                                ? 'Đang nhận đặt sân'
                                : 'Tạm ngừng nhận đặt mới',
                            style: TextStyle(
                              color: v.active
                                  ? AppColors.green
                                  : Colors.orange.shade900,
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              key: Key('server-venue-${v.id}'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ServerVenueDetail(
                                    session: widget.session,
                                    id: v.id,
                                    prices: widget.prices,
                                    blocks: widget.blocks,
                                  ),
                                ),
                              ),
                              child: Text(
                                widget.prices
                                    ? 'Chỉnh bảng giá'
                                    : widget.blocks
                                    ? 'Quản lý khóa giờ'
                                    : 'Chỉnh sửa',
                              ),
                            ),
                          ),
                        ]),
                      const Text(
                        'Giá và giờ khóa áp dụng cho đơn mới. Đơn đã đặt giữ nguyên giá. Cơ sở mới cần được admin duyệt trước khi nhận đặt. Hồ sơ cũ trên thiết bị chưa được nhập tự động lên máy chủ.',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                );
          return widget.embedded
              ? body
              : Scaffold(
                  appBar: _bar(title),
                  body: SafeArea(child: body),
                );
        },
      ),
    );
  }
}

class ServerVenueEditor extends StatefulWidget {
  const ServerVenueEditor({super.key, required this.session, this.venue});
  final DemoSession session;
  final OnlineVenue? venue;
  @override
  State<ServerVenueEditor> createState() => _ServerVenueEditorState();
}

class _ServerVenueEditorState extends State<ServerVenueEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.venue?.draft?['name'] as String? ?? widget.venue?.name ?? '',
  );
  late final address = TextEditingController(
    text:
        widget.venue?.draft?['address'] as String? ??
        widget.venue?.address ??
        '',
  );
  late final phone = TextEditingController(
    text: widget.venue?.draft?['phone'] as String? ?? widget.venue?.phone ?? '',
  );
  late String sport =
      widget.venue?.draft?['sport'] as String? ??
      widget.venue?.sport ??
      'Cầu lông';
  late int open =
          widget.venue?.draft?['openHour'] as int? ??
          widget.venue?.openHour ??
          6,
      close =
          widget.venue?.draft?['closeHour'] as int? ??
          widget.venue?.closeHour ??
          22;
  late bool active = widget.venue?.active ?? false;
  final requestId = const Uuid().v4();
  bool busy = false, locked = false;
  String? error;
  Map<String, Object?>? input;
  @override
  void dispose() {
    name.dispose();
    address.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    if (widget.venue?.reviewState == "pending") {
      setState(() => error = "Rút hồ sơ trước khi chỉnh sửa.");
      return;
    }
    if (open >= close) {
      setState(() => error = 'Giờ đóng cửa phải sau giờ mở cửa.');
      return;
    }
    final sync = widget.session.bookingSync!;
    input ??= {
      'name': name.text.trim(),
      'address': address.text.trim(),
      'sport': sport,
      'phone': phone.text.trim(),
      'openHour': open,
      'closeHour': close,
      'active': active,
      'revision': widget.venue?.revision,
      'requestId': requestId,
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.manage(() => sync.api.saveVenue(widget.venue?.id, input!));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _message(e);
          locked = e is! OnlineFailure || e.uncertain;
          if (!locked) input = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: _bar(widget.venue == null ? 'Thêm sân' : 'Chỉnh sửa sân'),
      body: SafeArea(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _card([
                const Text(
                  'Thông tin cơ bản',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextFormField(
                  key: const Key('server-venue-name'),
                  controller: name,
                  enabled: !busy && !locked,
                  decoration: const InputDecoration(labelText: 'Tên cơ sở *'),
                  maxLength: 200,
                  validator: (v) => _required(v, 3, 200),
                ),
                TextFormField(
                  key: const Key('server-venue-address'),
                  controller: address,
                  enabled: !busy && !locked,
                  decoration: const InputDecoration(labelText: 'Địa chỉ *'),
                  maxLength: 400,
                  minLines: 2,
                  maxLines: 3,
                  validator: (v) => _required(v, 5, 400),
                ),
                DropdownButtonFormField<String>(
                  initialValue: sport,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Môn thể thao *',
                  ),
                  items: venueSports
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: busy || locked
                      ? null
                      : (v) => setState(() => sport = v!),
                ),
                TextFormField(
                  key: const Key('server-venue-phone'),
                  controller: phone,
                  enabled: !busy && !locked,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Số điện thoại liên hệ *',
                  ),
                  validator: (v) =>
                      RegExp(r'^0[35789]\d{8}$').hasMatch(v?.trim() ?? '')
                      ? null
                      : 'Nhập số điện thoại Việt Nam gồm 10 chữ số',
                ),
              ]),
              _card([
                const Text(
                  'Giờ hoạt động',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                DropdownButtonFormField<int>(
                  initialValue: open,
                  decoration: const InputDecoration(labelText: 'Giờ mở cửa'),
                  items: [
                    for (var i = 0; i < 24; i++)
                      DropdownMenuItem(value: i, child: Text('$i:00')),
                  ],
                  onChanged: busy || locked
                      ? null
                      : (v) => setState(() => open = v!),
                ),
                DropdownButtonFormField<int>(
                  initialValue: close,
                  decoration: const InputDecoration(labelText: 'Giờ đóng cửa'),
                  items: [
                    for (var i = 1; i <= 24; i++)
                      DropdownMenuItem(value: i, child: Text('$i:00')),
                  ],
                  onChanged: busy || locked
                      ? null
                      : (v) => setState(() => close = v!),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nhận đặt sân mới'),
                  subtitle: const Text('Tạm ngừng không xóa các lịch đã đặt.'),
                  value: active,
                  onChanged: busy || locked
                      ? null
                      : (v) => setState(() => active = v),
                ),
              ]),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (locked)
                const Text(
                  'Chưa rõ kết quả lưu. Thử lại giữ nguyên mã yêu cầu; có thể quay lại và cập nhật danh sách.',
                ),
              FilledButton(
                key: const Key('server-save-venue'),
                onPressed: busy ? null : save,
                child: Text(
                  busy
                      ? 'Đang lưu…'
                      : locked
                      ? 'Thử lại cùng yêu cầu'
                      : 'Lưu thay đổi',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ServerVenueDetail extends StatefulWidget {
  const ServerVenueDetail({
    super.key,
    required this.session,
    required this.id,
    this.prices = false,
    this.blocks = false,
  });
  final DemoSession session;
  final String id;
  final bool prices, blocks;
  @override
  State<ServerVenueDetail> createState() => _ServerVenueDetailState();
}

class _ServerVenueDetailState extends State<ServerVenueDetail> {
  bool busy = false;
  String? error;
  Future<void> unblock(OnlineVenue v, Map<String, dynamic> b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mở khóa khung giờ?'),
        content: Text('${b['date']} · ${b['startHour']}:00 · ${b['reason']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Giữ khóa'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mở khóa'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() => busy = true);
    final sync = widget.session.bookingSync!;
    try {
      await sync.manage(
        () =>
            sync.api.unblock(v.id, b['id'] as String, b['revision'] as String),
      );
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    return BookingSyncBoundary(
      sync: sync,
      venueId: widget.id,
      child: AnimatedBuilder(
        animation: widget.session,
        builder: (context, _) {
          final v = sync.user?.owner == true
              ? sync.managedVenues.where((v) => v.id == widget.id).firstOrNull
              : null;
          return Scaffold(
            appBar: _bar(
              widget.prices
                  ? 'Bảng giá'
                  : widget.blocks
                  ? 'Khóa giờ sân'
                  : 'Chi tiết cơ sở',
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  BookingSyncStatus(sync: sync),
                  if (v == null)
                    const Text(
                      'Không tìm thấy cơ sở hoặc bạn không có quyền truy cập.',
                    )
                  else ...[
                    if (!widget.prices && !widget.blocks) ...[
                      Text('Hồ sơ: ${reviewStateLabel(v.reviewState)}'),
                      if (v.reviewNote.isNotEmpty)
                        Text('Phản hồi: ${v.reviewNote}'),
                      if (v.adminSuspended)
                        const Text('Admin tạm khóa nhận đặt mới.'),
                      OutlinedButton.icon(
                        key: const Key('venue-submission-open'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ServerSubmissionScreen(
                              session: widget.session,
                              venueId: v.id,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('Hồ sơ xét duyệt & lịch sử'),
                      ),
                    ],
                    if (v.coverFileId != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ServerMediaImage(
                          session: widget.session,
                          id: v.coverFileId!,
                          height: 180,
                        ),
                      ),
                    if (!widget.prices && !widget.blocks)
                      OutlinedButton.icon(
                        key: const Key('server-venue-media'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ServerMediaScreen(
                              session: widget.session,
                              venueId: v.id,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Ảnh sân & giấy tờ'),
                      ),
                    _card([
                      Text(
                        v.name,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(v.address),
                      Text('Chính sách hủy: ${v.cancellationPolicy.summary}'),
                      TextButton.icon(
                        key: const Key('api-edit-cancellation-policy'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ServerCancellationPolicyForm(
                              session: widget.session,
                              venue: v,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.policy_outlined),
                        label: const Text('Chỉnh chính sách hủy'),
                      ),
                      Text('${v.sport} · ${v.openHour}:00–${v.closeHour}:00'),
                      Text(
                        v.active && v.hasPublished && !v.adminSuspended
                            ? 'Đang nhận lịch mới'
                            : 'Tạm ngừng nhận lịch mới',
                      ),
                      if (!widget.prices && !widget.blocks)
                        TextButton.icon(
                          key: const Key('server-edit-venue'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => ServerVenueEditor(
                                session: widget.session,
                                venue: v,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Chỉnh sửa thông tin'),
                        ),
                    ]),
                    if (!widget.blocks) ...[
                      const Text(
                        'Sân con & giá thuê',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      for (final c in v.courts)
                        _card([
                          Text(
                            c.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${bookingMoney(c.price)}/giờ · ${c.active ? 'Mở đặt mới' : 'Tạm đóng'}',
                          ),
                          Text('${c.bands.length} dòng giá theo khung giờ'),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            children: [
                              TextButton(
                                key: Key('server-edit-court-${c.id}'),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => _CourtForm(
                                      session: widget.session,
                                      venue: v,
                                      court: c,
                                    ),
                                  ),
                                ),
                                child: const Text('Chỉnh sửa sân con'),
                              ),
                              TextButton(
                                key: Key('server-prices-${c.id}'),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => _PricesForm(
                                      session: widget.session,
                                      venue: v,
                                      court: c,
                                    ),
                                  ),
                                ),
                                child: const Text('Bảng giá'),
                              ),
                            ],
                          ),
                        ]),
                      if (v.courts.length < 20)
                        OutlinedButton.icon(
                          key: const Key('server-add-court'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  _CourtForm(session: widget.session, venue: v),
                            ),
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Thêm sân con'),
                        ),
                    ],
                    if (!widget.prices) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Khung giờ bị khóa',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (v.blocks.isEmpty)
                        const Text('Chưa có giờ khóa trong thời gian tới.'),
                      for (final b in v.blocks)
                        _card([
                          Text(
                            '${v.courts.where((c) => c.id == b['courtId']).firstOrNull?.name ?? 'Sân'} · ${b['date']}',
                          ),
                          Text(
                            '${b['startHour']}:00–${(b['startHour'] as int) + (b['hours'] as int)}:00',
                          ),
                          Text(b['reason'] as String),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: busy ? null : () => unblock(v, b),
                              child: const Text('Mở khóa'),
                            ),
                          ),
                        ]),
                      if (v.courts.isNotEmpty)
                        FilledButton.icon(
                          key: const Key('server-add-block'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  _BlockForm(session: widget.session, venue: v),
                            ),
                          ),
                          icon: const Icon(Icons.lock_clock_outlined),
                          label: const Text('Khóa khung giờ'),
                        ),
                    ],
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CourtForm extends StatefulWidget {
  const _CourtForm({required this.session, required this.venue, this.court});
  final DemoSession session;
  final OnlineVenue venue;
  final OnlineCourt? court;
  @override
  State<_CourtForm> createState() => _CourtFormState();
}

class _CourtFormState extends State<_CourtForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.court?.name ?? '');
  late final price = TextEditingController(
    text: '${widget.court?.price ?? 120000}',
  );
  late bool active = widget.court?.active ?? true;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || busy) return;
    setState(() => busy = true);
    final sync = widget.session.bookingSync!;
    try {
      await sync.manage(
        () => sync.api.saveCourt(widget.venue.id, widget.court?.id, {
          'name': name.text.trim(),
          'pricePerHour': int.parse(price.text),
          'active': active,
          'revision': widget.court?.revision,
        }),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: _bar(widget.court == null ? 'Thêm sân con' : 'Chỉnh sửa sân con'),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(widget.venue.name),
            TextFormField(
              key: const Key('server-court-name'),
              controller: name,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'Tên sân con'),
              maxLength: 100,
              validator: (v) => _required(v, 2, 100),
            ),
            TextFormField(
              key: const Key('server-court-price'),
              controller: price,
              enabled: !busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Giá mặc định (đ/giờ)',
              ),
              validator: _price,
            ),
            SwitchListTile(
              title: const Text('Mở đặt mới'),
              subtitle: const Text('Đóng sân không xóa các đơn đã đặt.'),
              value: active,
              onChanged: busy ? null : (v) => setState(() => active = v),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              key: const Key('server-save-court'),
              onPressed: busy ? null : save,
              child: Text(busy ? 'Đang lưu…' : 'Lưu sân con'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PricesForm extends StatefulWidget {
  const _PricesForm({
    required this.session,
    required this.venue,
    required this.court,
  });
  final DemoSession session;
  final OnlineVenue venue;
  final OnlineCourt court;
  @override
  State<_PricesForm> createState() => _PricesFormState();
}

class _PricesFormState extends State<_PricesForm> {
  late final bands = widget.court.bands
      .map((b) => Map<String, dynamic>.from(b))
      .toList();
  bool busy = false;
  String? error;
  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    final sync = widget.session.bookingSync!;
    try {
      await sync.manage(
        () => sync.api.savePrices(widget.venue.id, widget.court.id, {
          'revision': widget.court.revision,
          'bands': bands,
        }),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: _bar('Bảng giá ${widget.court.name}'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Giá mặc định: ${bookingMoney(widget.court.price)}/giờ'),
          const Text(
            'Ngoài các khung giờ dưới đây sẽ dùng giá mặc định. Giá mới chỉ áp dụng cho đơn mới; không thay đổi đơn đã đặt.',
          ),
          for (final entry in bands.indexed)
            _card([
              Text(
                '${entry.$2['weekday'] == 7 ? 'Chủ nhật' : 'Thứ ${(entry.$2['weekday'] as int) + 1}'} · ${entry.$2['fromHour']}:00–${entry.$2['toHour']}:00',
              ),
              Text('${entry.$2['fromDate']} → ${entry.$2['toDate']}'),
              Text('${bookingMoney(entry.$2['price'] as int)}/giờ'),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => bands.removeAt(entry.$1)),
                child: const Text('Xóa dòng'),
              ),
            ]),
          if (bands.length < 100)
            OutlinedButton.icon(
              key: const Key('server-add-price-band'),
              onPressed: busy
                  ? null
                  : () async {
                      final band = await showDialog<Map<String, dynamic>>(
                        context: context,
                        builder: (_) => _BandDialog(venue: widget.venue),
                      );
                      if (mounted && band != null) {
                        setState(() => bands.add(band));
                      }
                    },
              icon: const Icon(Icons.add),
              label: const Text('Thêm khung giá'),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            key: const Key('server-save-prices'),
            onPressed: busy ? null : save,
            child: Text(busy ? 'Đang lưu…' : 'Áp dụng bảng giá'),
          ),
        ],
      ),
    ),
  );
}

class _BandDialog extends StatefulWidget {
  const _BandDialog({required this.venue});
  final OnlineVenue venue;
  @override
  State<_BandDialog> createState() => _BandDialogState();
}

class _BandDialogState extends State<_BandDialog> {
  final form = GlobalKey<FormState>();
  final price = TextEditingController();
  int weekday = 1;
  late int from = widget.venue.openHour, to = widget.venue.closeHour;
  DateTime first = BookingSync.today(),
      last = BookingSync.today().add(const Duration(days: 365));
  String? error;
  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }

  Future<void> date(bool start) async {
    final d = await showDatePicker(
      context: context,
      initialDate: start ? first : last,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (mounted && d != null) {
      setState(() {
        if (start) {
          first = d;
        } else {
          last = d;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thêm khung giá'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              initialValue: weekday,
              isExpanded: true,
              items: [
                for (var i = 1; i <= 7; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(i == 7 ? 'Chủ nhật' : 'Thứ ${i + 1}'),
                  ),
              ],
              onChanged: (v) => setState(() => weekday = v!),
            ),
            DropdownButtonFormField<int>(
              initialValue: from,
              decoration: const InputDecoration(labelText: 'Từ giờ'),
              items: [
                for (
                  var h = widget.venue.openHour;
                  h < widget.venue.closeHour;
                  h++
                )
                  DropdownMenuItem(value: h, child: Text('$h:00')),
              ],
              onChanged: (v) => setState(() => from = v!),
            ),
            DropdownButtonFormField<int>(
              initialValue: to,
              decoration: const InputDecoration(labelText: 'Đến giờ'),
              items: [
                for (
                  var h = widget.venue.openHour + 1;
                  h <= widget.venue.closeHour;
                  h++
                )
                  DropdownMenuItem(value: h, child: Text('$h:00')),
              ],
              onChanged: (v) => setState(() => to = v!),
            ),
            TextButton(
              onPressed: () => date(true),
              child: Text('Từ ngày ${bookingDate(first)}'),
            ),
            TextButton(
              onPressed: () => date(false),
              child: Text('Đến ngày ${bookingDate(last)}'),
            ),
            TextFormField(
              key: const Key('server-band-price'),
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Giá (đ/giờ)'),
              validator: _price,
            ),
            if (error != null) Text(error!),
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
        key: const Key('server-confirm-band'),
        onPressed: () {
          if (!form.currentState!.validate()) return;
          if (from >= to || first.isAfter(last)) {
            setState(() => error = 'Kiểm tra khung giờ và ngày hiệu lực.');
            return;
          }
          Navigator.pop(context, {
            'weekday': weekday,
            'fromHour': from,
            'toHour': to,
            'fromDate': BookingSync.date(first),
            'toDate': BookingSync.date(last),
            'price': int.parse(price.text),
          });
        },
        child: const Text('Thêm'),
      ),
    ],
  );
}

class _BlockForm extends StatefulWidget {
  const _BlockForm({required this.session, required this.venue});
  final DemoSession session;
  final OnlineVenue venue;
  @override
  State<_BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<_BlockForm> {
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  late int court = widget.venue.courts.first.id, start = widget.venue.openHour;
  int hours = 1;
  DateTime day = BookingSync.today().add(const Duration(days: 1));
  final requestId = const Uuid().v4();
  Map<String, Object?>? input;
  bool busy = false, locked = false;
  String? error;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    if (start + hours > widget.venue.closeHour) {
      setState(() => error = 'Giờ khóa vượt giờ đóng cửa.');
      return;
    }
    final sync = widget.session.bookingSync!;
    input ??= {
      'courtId': court,
      'date': BookingSync.date(day),
      'startHour': start,
      'hours': hours,
      'reason': reason.text.trim(),
      'requestId': requestId,
    };
    setState(() => busy = true);
    try {
      await sync.manage(() => sync.api.block(widget.venue.id, input!));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _message(e);
          locked = e is! OnlineFailure || e.uncertain;
          if (!locked) input = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: _bar('Khóa khung giờ'),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(widget.venue.name),
            DropdownButtonFormField<int>(
              initialValue: court,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sân con'),
              items: widget.venue.courts
                  .map(
                    (c) => DropdownMenuItem(value: c.id, child: Text(c.name)),
                  )
                  .toList(),
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => court = v!),
            ),
            TextButton(
              key: const Key('server-block-date'),
              onPressed: busy || locked
                  ? null
                  : () async {
                      final today = BookingSync.today();
                      final d = await showDatePicker(
                        context: context,
                        initialDate: day,
                        firstDate: today,
                        lastDate: today.add(const Duration(days: 30)),
                      );
                      if (mounted && d != null) setState(() => day = d);
                    },
              child: Text('Ngày ${bookingDate(day)}'),
            ),
            DropdownButtonFormField<int>(
              initialValue: start,
              decoration: const InputDecoration(labelText: 'Giờ bắt đầu'),
              items: [
                for (
                  var h = widget.venue.openHour;
                  h < widget.venue.closeHour;
                  h++
                )
                  DropdownMenuItem(value: h, child: Text('$h:00')),
              ],
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => start = v!),
            ),
            DropdownButtonFormField<int>(
              initialValue: hours,
              decoration: const InputDecoration(labelText: 'Số giờ khóa'),
              items: [
                for (
                  var h = 1;
                  h <= widget.venue.closeHour - widget.venue.openHour;
                  h++
                )
                  DropdownMenuItem(value: h, child: Text('$h giờ')),
              ],
              onChanged: busy || locked
                  ? null
                  : (v) => setState(() => hours = v!),
            ),
            TextFormField(
              key: const Key('server-block-reason'),
              controller: reason,
              enabled: !busy && !locked,
              decoration: const InputDecoration(labelText: 'Lý do khóa'),
              maxLength: 300,
              validator: (v) => _required(v, 3, 300),
            ),
            const Text(
              'Không thể khóa đè lên lịch khách đã đặt hoặc khung giờ đã khóa.',
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              key: const Key('server-save-block'),
              onPressed: busy ? null : save,
              child: Text(
                busy
                    ? 'Đang lưu…'
                    : locked
                    ? 'Thử lại cùng yêu cầu'
                    : 'Khóa khung giờ',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
