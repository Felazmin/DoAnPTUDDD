import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'api_snapshot.dart';
import 'booking_sync.dart';
import 'online_api.dart';

String voucherTerms(Map<String, dynamic> v) => v['kind'] == 'percent'
    ? 'Giảm ${v['value']}% · Tối đa ${bookingMoney(v['maxDiscount'] as int)}'
    : 'Giảm ${bookingMoney(v['value'] as int)}';
AppBar voucherBar(String title) => AppBar(
  title: Text(title),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);

class ServerVoucherWallet extends StatefulWidget {
  const ServerVoucherWallet({
    super.key,
    required this.session,
    this.subtotal,
    this.venue,
    this.manage = false,
  });
  final DemoSession session;
  final int? subtotal;
  final String? venue;
  final bool manage;
  @override
  State<ServerVoucherWallet> createState() => _WalletState();
}

class _WalletState extends State<ServerVoucherWallet> {
  int page = 1;
  String search = '';
  final code = TextEditingController();
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    final role = sync.user?.role ?? 'customer';
    final authorized =
        widget.session.user != null &&
        (widget.manage
            ? ['owner', 'admin'].contains(role)
            : role == 'customer');
    return Scaffold(
      appBar: voucherBar(widget.manage ? 'Quản lý ưu đãi' : 'Ví ưu đãi'),
      body: !authorized
          ? const Center(
              child: Text('Vui lòng đăng nhập đúng vai trò để xem ưu đãi.'),
            )
          : ApiSnapshot(
              session: widget.session,
              role: role,
              identity: '${widget.manage}/$page/$search/${widget.venue}',
              scopes: const {'vouchers'},
              load: () => sync.api.vouchers(
                manage: widget.manage,
                page: page,
                search: search,
                venue: widget.venue,
              ),
              builder: (c, data, busy, error, reload) {
                final items = (data?['items'] as List? ?? [])
                    .cast<Map<String, dynamic>>();
                final total = data?['total'] as int? ?? 0;
                return RefreshIndicator(
                  onRefresh: reload,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (widget.manage)
                        FilledButton.icon(
                          key: const Key('voucher-create'),
                          onPressed: busy
                              ? null
                              : () async {
                                  final result = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ServerVoucherForm(
                                        session: widget.session,
                                      ),
                                    ),
                                  );
                                  if (mounted && result == true) await reload();
                                },
                          icon: const Icon(Icons.add),
                          label: const Text('Tạo ưu đãi'),
                        ),
                      if (!widget.manage) ...[
                        const Text(
                          'Mỗi lịch dùng một mã. Điều kiện và lượt dùng được kiểm tra lại khi xác nhận đặt sân. Lượt được trả lại khi chủ sân duyệt hủy lịch; không quy đổi thành tiền.',
                        ),
                        const SizedBox(height: 12),
                        if (widget.subtotal != null) ...[
                          TextField(
                            key: const Key('voucher-code-input'),
                            controller: code,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 30,
                            decoration: const InputDecoration(
                              labelText: 'Nhập mã ưu đãi',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          FilledButton(
                            key: const Key('voucher-use-code'),
                            onPressed: () => Navigator.pop(
                              context,
                              code.text.trim().toUpperCase(),
                            ),
                            child: const Text('Kiểm tra và áp dụng mã'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, ''),
                            child: const Text('Không dùng ưu đãi'),
                          ),
                        ],
                      ],
                      TextField(
                        key: const Key('voucher-search'),
                        decoration: const InputDecoration(
                          labelText: 'Tìm theo mã hoặc tên',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onSubmitted: (v) => setState(() {
                          page = 1;
                          search = v.trim();
                        }),
                      ),
                      snapshotStatus(busy, error, reload),
                      Text(
                        '$total ưu đãi',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      if (data != null && items.isEmpty)
                        const Text('Chưa có mã ưu đãi phù hợp.'),
                      for (final v in items)
                        Card(
                          color: Colors.white,
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  v['title'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    color: AppColors.darkGreen,
                                  ),
                                ),
                                SelectableText(
                                  v['code'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(voucherTerms(v)),
                                Text(
                                  'Đơn tối thiểu ${bookingMoney(v['minimum'] as int)}',
                                ),
                                Text('Phạm vi: ${v['scope']}'),
                                if ((v['sport'] as String).isNotEmpty)
                                  Text('Môn: ${v['sport']}'),
                                Text(
                                  'Áp dụng khi đặt từ ${v['fromDate']} đến ${v['toDate']} (giờ Việt Nam)',
                                ),
                                Text(
                                  'Còn ${v['remaining']}/${v['totalLimit']} lượt · Mỗi khách tối đa ${v['perCustomerLimit']} lượt',
                                ),
                                if (!widget.manage)
                                  Text('Bạn còn ${v['myRemaining']} lượt'),
                                if (widget.manage) ...[
                                  Text(
                                    v['active'] != true
                                        ? 'Đã tạm ngưng'
                                        : v['toDate'].toString().compareTo(
                                                v['serverDate'].toString(),
                                              ) <
                                              0
                                        ? 'Đã hết hạn'
                                        : v['fromDate'].toString().compareTo(
                                                v['serverDate'].toString(),
                                              ) >
                                              0
                                        ? 'Chưa đến ngày áp dụng'
                                        : 'Đang áp dụng',
                                  ),
                                  OutlinedButton(
                                    key: ValueKey('voucher-edit-${v['code']}'),
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final result =
                                                await Navigator.push<bool>(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ServerVoucherForm(
                                                          session:
                                                              widget.session,
                                                          voucher: v,
                                                        ),
                                                  ),
                                                );
                                            if (mounted && result == true) {
                                              await reload();
                                            }
                                          },
                                    child: const Text('Chỉnh sửa / tạm ngưng'),
                                  ),
                                ] else if (widget.subtotal != null)
                                  FilledButton(
                                    key: ValueKey(
                                      'server-voucher-${v['code']}',
                                    ),
                                    onPressed:
                                        (v['remaining'] as int) <= 0 ||
                                            (v['myRemaining'] as int) <= 0 ||
                                            widget.subtotal! <
                                                (v['minimum'] as int)
                                        ? null
                                        : () => Navigator.pop(
                                            context,
                                            v['code'] as String,
                                          ),
                                    child: const Text('Kiểm tra và áp dụng'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Trang trước',
                            onPressed: busy || page <= 1
                                ? null
                                : () => setState(() => page--),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text(
                            'Trang $page / ${((total + 19) ~/ 20).clamp(1, 99999)}',
                          ),
                          IconButton(
                            tooltip: 'Trang sau',
                            onPressed: busy || page * 20 >= total
                                ? null
                                : () => setState(() => page++),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class ServerVoucherForm extends StatefulWidget {
  const ServerVoucherForm({super.key, required this.session, this.voucher});
  final DemoSession session;
  final Map<String, dynamic>? voucher;
  @override
  State<ServerVoucherForm> createState() => _FormState();
}

class _FormState extends State<ServerVoucherForm> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{
    for (final key in [
      'code',
      'title',
      'sport',
      'value',
      'maxDiscount',
      'minimum',
      'totalLimit',
      'perCustomerLimit',
    ])
      key: TextEditingController(),
  };
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  List<OnlineVenue> venues = [];
  String? venueId, error;
  String kind = 'percent';
  DateTime from = BookingSync.today(),
      to = BookingSync.today().add(const Duration(days: 30));
  bool active = true, busy = false, loaded = false;
  Map<String, Object?>? pending;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      ['owner', 'admin'].contains(sync.user?.role);
  bool get locked => busy || pending != null;
  @override
  void initState() {
    super.initState();
    final v = widget.voucher;
    for (final e in fields.entries) {
      e.value.text =
          '${v?[e.key] ?? const {'value': 10, 'maxDiscount': 30000, 'minimum': 120000, 'totalLimit': 20, 'perCustomerLimit': 1}[e.key] ?? ''}';
    }
    if (v != null) {
      kind = v['kind'] as String;
      venueId = v['venueId'] as String?;
      active = v['active'] == true;
      from = DateTime.parse(v['fromDate'] as String);
      to = DateTime.parse(v['toDate'] as String);
    }
    load();
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final result = sync.user?.owner == true
          ? await sync.api.ownerVenues()
          : await sync.api.venues();
      if (mounted && same) {
        setState(() {
          venues = result;
          loaded = true;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && same) {
        setState(
          () => error = e is OnlineFailure ? e.message : 'Chưa tải được cơ sở.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (!same || busy || !loaded) return;
    if (pending == null) {
      if (!form.currentState!.validate()) return;
      if (to.isBefore(from)) {
        setState(() => error = 'Ngày kết thúc không được trước ngày bắt đầu.');
        return;
      }
      final nums = {
        for (final key in [
          'value',
          'maxDiscount',
          'minimum',
          'totalLimit',
          'perCustomerLimit',
        ])
          key: key == 'maxDiscount' && kind == 'amount'
              ? int.tryParse(fields[key]!.text) ?? 0
              : int.parse(fields[key]!.text),
      };
      if (nums['perCustomerLimit']! > nums['totalLimit']!) {
        setState(() => error = 'Lượt mỗi khách không được vượt tổng lượt.');
        return;
      }
      if (kind == 'amount' && nums['minimum']! < nums['value']! + 1000) {
        setState(
          () => error = 'Đơn tối thiểu cần lớn hơn mức giảm ít nhất 1.000đ.',
        );
        return;
      }
      pending = {
        'requestId': const Uuid().v4(),
        'code': fields['code']!.text.trim().toUpperCase(),
        'title': fields['title']!.text.trim(),
        'sport': fields['sport']!.text.trim(),
        'venueId': venueId,
        'kind': kind,
        ...nums,
        'active': active,
        'fromDate': BookingSync.date(from),
        'toDate': BookingSync.date(to),
        'revision': widget.voucher?['revision'] ?? '',
      };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.api.saveVoucher(widget.voucher?['id'] as String?, pending!);
      if (mounted && same) Navigator.pop(context, true);
    } catch (e) {
      if (mounted && same) {
        setState(() {
          error = e is OnlineFailure
              ? e.message
              : 'Chưa xác nhận được kết quả lưu. Hãy thử lại cùng yêu cầu.';
          if (e is OnlineFailure && !e.uncertain) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget number(String key, String label, {int min = 0, int max = 10000000}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey('voucher-form-$key'),
          controller: fields[key],
          enabled: loaded && !locked,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 8,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (v) {
            final n = int.tryParse(v ?? '');
            return n == null || n < min || n > max
                ? 'Nhập số từ $min đến $max'
                : null;
          },
        ),
      );
  Future<void> pick(bool start) async {
    final date = await showDatePicker(
      context: context,
      initialDate: start ? from : to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date != null && mounted && same && !locked) {
      setState(() {
        if (start) {
          from = date;
        } else {
          to = date;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (c, _) => Scaffold(
      appBar: voucherBar(
        widget.voucher == null ? 'Tạo ưu đãi' : 'Chỉnh sửa ưu đãi',
      ),
      body: !same
          ? const Center(
              child: Text('Tài khoản không có quyền quản lý ưu đãi.'),
            )
          : Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Mã áp dụng cho một lịch đặt sân, không cộng dồn. Lượt được giữ khi tạo lịch và được trả lại khi chủ sân duyệt hủy.',
                  ),
                  if (busy) const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('voucher-form-code'),
                    controller: fields['code'],
                    enabled: loaded && !locked && widget.voucher == null,
                    maxLength: 30,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Mã ưu đãi',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        RegExp(r'^[A-Z0-9_-]{3,30}$')
                            .hasMatch((v ?? '').trim().toUpperCase())
                        ? null
                        : 'Nhập mã 3–30 ký tự không dấu',
                  ),
                  TextFormField(
                    key: const Key('voucher-form-title'),
                    controller: fields['title'],
                    enabled: loaded && !locked,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Tên ưu đãi',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v?.trim().length ?? 0) < 3
                        ? 'Nhập tên ít nhất 3 ký tự'
                        : null,
                  ),
                  DropdownButtonFormField<String>(
                    key: ValueKey('voucher-form-scope-$loaded'),
                    initialValue: venueId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Phạm vi cơ sở',
                    ),
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text(
                          sync.user?.owner == true ||
                                  widget.voucher?['ownerIssued'] == true
                              ? 'Các cơ sở của chủ sân'
                              : 'Toàn hệ thống',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final v in venues)
                        DropdownMenuItem(
                          value: v.id,
                          child: Text(
                            v.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (venueId != null &&
                          !venues.any((v) => v.id == venueId))
                        DropdownMenuItem(
                          value: venueId,
                          child: Text(
                            widget.voucher?['scope'] as String? ??
                                'Cơ sở đã chọn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: !loaded || locked
                        ? null
                        : (v) => setState(() => venueId = v),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: fields['sport'],
                    enabled: loaded && !locked,
                    maxLength: 40,
                    decoration: const InputDecoration(
                      labelText: 'Môn thể thao (để trống nếu áp dụng mọi môn)',
                      helperText: 'Nhập đúng tên môn như trên hồ sơ sân.',
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in {
                        'percent': 'Giảm phần trăm',
                        'amount': 'Giảm số tiền',
                      }.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: kind == e.key,
                          onSelected: !loaded || locked
                              ? null
                              : (_) => setState(() => kind = e.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  number(
                    'value',
                    kind == 'percent' ? 'Phần trăm giảm' : 'Số tiền giảm (đ)',
                    min: 1,
                    max: kind == 'percent' ? 90 : 1000000,
                  ),
                  if (kind == 'percent')
                    number('maxDiscount', 'Giảm tối đa (đ)', min: 1),
                  number('minimum', 'Đơn tối thiểu (đ)'),
                  number(
                    'totalLimit',
                    'Tổng lượt tối đa',
                    min: 1,
                    max: 1000000,
                  ),
                  number(
                    'perCustomerLimit',
                    'Lượt tối đa mỗi khách',
                    min: 1,
                    max: 10000,
                  ),
                  OutlinedButton(
                    onPressed: !loaded || locked ? null : () => pick(true),
                    child: Text('Từ ngày: ${BookingSync.date(from)}'),
                  ),
                  OutlinedButton(
                    onPressed: !loaded || locked ? null : () => pick(false),
                    child: Text('Đến ngày: ${BookingSync.date(to)}'),
                  ),
                  SwitchListTile(
                    title: const Text('Cho phép sử dụng mã'),
                    value: active,
                    onChanged: !loaded || locked
                        ? null
                        : (v) => setState(() => active = v),
                  ),
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  if (!loaded)
                    TextButton(
                      onPressed: busy ? null : load,
                      child: const Text('Tải lại cơ sở'),
                    ),
                  FilledButton(
                    key: const Key('voucher-form-save'),
                    onPressed: !loaded || busy ? null : save,
                    child: Text(
                      pending != null
                          ? 'Thử lưu lại cùng yêu cầu'
                          : 'Lưu ưu đãi',
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}
