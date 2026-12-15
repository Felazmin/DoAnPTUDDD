part of '../screens/customer_social_screen.dart';

class ServerTournamentManager extends StatefulWidget {
  const ServerTournamentManager({
    super.key,
    required this.session,
    this.embedded = false,
  });
  final DemoSession session;
  final bool embedded;
  @override
  State<ServerTournamentManager> createState() =>
      _ServerTournamentManagerState();
}

class _ServerTournamentManagerState extends State<ServerTournamentManager>
    with _PrivateSocial<ServerTournamentManager> {
  @override
  DemoSession get session => widget.session;
  int page = 1, total = 0;
  List<Map<String, dynamic>> items = [];
  @override
  bool busy = false;
  String? error;
  Map<String, Object?>? pending;
  String? pendingId;
  @override
  Future<void> load() async {
    if (!same || busy || pending != null) return;
    setState(() => busy = true);
    try {
      final result = await sync.api.tournamentManageEvents(page);
      if (mounted && same) {
        setState(() {
          items = (result['items'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
          error = null;
        });
      }
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) setState(() => error = _apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? e]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerTournamentEventForm(session: session, event: e),
      ),
    );
    if (mounted) await load();
  }

  Future<void> cancel(Map<String, dynamic> e) async {
    if (busy || !same) return;
    if (pending == null) {
      final note = await _socialInput(
        context,
        'Hủy sự kiện giải đấu',
        'Lý do hủy *',
      );
      if (note == null || !mounted || !same) return;
      pending = {
        'requestId': const Uuid().v4(),
        'revision': e['revision'],
        'note': note,
      };
      pendingId = e['id'] as String;
    }
    setState(() => busy = true);
    try {
      await sync.api.tournamentCancelEvent(pendingId!, pending!);
      if (!same) return;
      pending = null;
      pendingId = null;
      if (mounted) {
        setState(() => busy = false);
        await load();
      }
    } catch (ex) {
      if (same && ex is OnlineFailure && ex.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(ex);
          if (ex is OnlineFailure && !ex.uncertain) {
            pending = null;
            pendingId = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: session,
      builder: (context, _) =>
          !same || !['owner', 'admin', 'employee'].contains(sync.user?.role)
          ? const Center(child: Text('Cần tài khoản quản lý có quyền tại sân.'))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const Text(
                    'Sự kiện giải đấu tại sân',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  if (sync.user?.owner == true)
                    _button(
                      'Tạo sự kiện giải đấu',
                      busy || pending != null ? null : () => edit(),
                      key: const Key('api-tournament-event-add'),
                    ),
                  if (sync.user?.role != 'admin')
                    OutlinedButton.icon(
                      onPressed: () => _push(
                        context,
                        ServerTournamentTickets(session: session, manage: true),
                      ),
                      icon: const Icon(Icons.confirmation_number_outlined),
                      label: const Text('Vé, chứng từ, check-in & hoàn tiền'),
                    ),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) _notice(error!, warning: true),
                  if (pending != null)
                    _button(
                      'Thử lại hủy sự kiện',
                      busy
                          ? null
                          : () => cancel(
                              items
                                      .where((e) => e['id'] == pendingId)
                                      .firstOrNull ??
                                  {},
                            ),
                    ),
                  if (items.isEmpty && !busy)
                    _notice(
                      'Chưa có sự kiện giải đấu. Tạo sự kiện tại cơ sở đã được duyệt để mở bán vé.',
                    ),
                  for (final e in items)
                    _apiSection(e['title'] as String, [
                      Text(e['venueName'] as String),
                      Text(_apiTime(e)),
                      _apiRow(
                        'Chỗ đang giữ / sức chứa',
                        '${e['reserved']} / ${e['capacity']}',
                      ),
                      _apiRow('Giá', bookingMoney(e['price'] as int)),
                      Text(
                        e['cancelledAt'] != null
                            ? 'Đã hủy sự kiện'
                            : e['active'] == true
                            ? 'Đang hiển thị/bán vé'
                            : 'Đang dừng bán vé',
                      ),
                      _button(
                        'Lịch đấu, kết quả & xếp hạng',
                        () => _push(
                          context,
                          ServerTournamentMatches(
                            session: session,
                            eventId: e['id'] as String,
                          ),
                        ),
                      ),
                      if (e['cancelledAt'] == null &&
                          sync.user?.owner == true) ...[
                        _button(
                          'Chỉnh sửa sự kiện',
                          busy || pending != null ? null : () => edit(e),
                        ),
                        if (DateTime.parse(e['start'] as String)
                            .isAfter(DateTime.now()))
                          TextButton(
                            onPressed: busy || pending != null
                                ? null
                                : () => cancel(e),
                            child: const Text('Hủy sự kiện & xử lý các vé'),
                          ),
                      ],
                    ]),
                  _apiPages(page, total, busy || pending != null, (p) {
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
            backgroundColor: _background,
            appBar: _apiHeader('Quản lý giải đấu'),
            body: body,
          );
  }
}

class ServerTournamentEventForm extends StatefulWidget {
  const ServerTournamentEventForm({
    super.key,
    required this.session,
    this.event,
  });
  final DemoSession session;
  final Map<String, dynamic>? event;
  @override
  State<ServerTournamentEventForm> createState() =>
      _ServerTournamentEventFormState();
}

class _ServerTournamentEventFormState extends State<ServerTournamentEventForm> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.owner == true;
  late final title = TextEditingController(
        text: widget.event?['title'] as String? ?? '',
      ),
      description = TextEditingController(
        text: widget.event?['description'] as String? ?? '',
      ),
      capacity = TextEditingController(
        text: '${widget.event?['capacity'] ?? 12}',
      ),
      price = TextEditingController(text: '${widget.event?['price'] ?? 89000}');
  late DateTime day = widget.event == null
      ? BookingSync.today().add(const Duration(days: 1))
      : DateTime(
          _apiVn(widget.event!['start']).year,
          _apiVn(widget.event!['start']).month,
          _apiVn(widget.event!['start']).day,
        );
  late int slot = widget.event == null
          ? 18
          : _apiVn(widget.event!['start']).hour * 2 +
                _apiVn(widget.event!['start']).minute ~/ 30,
      minutes = widget.event?['minutes'] as int? ?? 90;
  late bool active = widget.event?['active'] as bool? ?? true;
  late String? venue = widget.event?['venueId'] as String?;
  Set<int> courts = {};
  List<OnlineVenue> venues = [];
  bool busy = false;
  String? error;
  Map<String, Object?>? pending;
  final form = GlobalKey<FormState>();
  bool get immutable => widget.event?['hasOrders'] == true;
  @override
  void initState() {
    super.initState();
    courts = {
      for (final c in (widget.event?['courts'] as List? ?? []))
        (c as Map)['id'] as int,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(load());
    });
  }

  Future<void> load() async {
    if (!same) return;
    setState(() => busy = true);
    try {
      final rows = await sync.api.ownerVenues();
      if (mounted && same) setState(() => venues = rows);
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) setState(() => error = _apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    capacity.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!same || busy) return;
    if (pending == null) {
      if (!form.currentState!.validate()) return;
      final c = int.tryParse(capacity.text), p = int.tryParse(price.text);
      if (title.text.trim().length < 3 ||
          description.text.trim().length < 10 ||
          c == null ||
          c < 1 ||
          c > 32 ||
          p == null ||
          p < 10000 ||
          p > 1000000 ||
          p % 1000 != 0) {
        setState(() => error = 'Kiểm tra tên, mô tả, sức chứa và giá vé.');
        return;
      }
      if (venue == null || courts.isEmpty) {
        setState(() => error = 'Chọn cơ sở và ít nhất một sân con.');
        return;
      }
      pending = {
        'requestId': const Uuid().v4(),
        'revision': widget.event?['revision'],
        'venueId': venue,
        'title': title.text.trim(),
        'description': description.text.trim(),
        'start':
            '${BookingSync.date(day)}T${(slot ~/ 2).toString().padLeft(2, '0')}:${slot.isEven ? '00' : '30'}:00+07:00',
        'minutes': minutes,
        'capacity': int.parse(capacity.text),
        'price': int.parse(price.text),
        'active': active,
        'courtIds': courts.toList()..sort(),
      };
    }
    setState(() => busy = true);
    try {
      await sync.api.tournamentSaveEvent(
        widget.event?['id'] as String?,
        pending!,
      );
      if (mounted && same) Navigator.pop(context);
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && !e.uncertain) pending = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices =
        venues.where((v) => v.id == venue).firstOrNull?.courts ?? [];
    final locked = busy || pending != null;
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => PopScope(
        canPop: !busy,
        child: Scaffold(
          backgroundColor: _background,
          appBar: _apiHeader(
            widget.event == null
                ? 'Tạo sự kiện giải đấu'
                : 'Chỉnh sửa giải đấu',
          ),
          body: !same
              ? const Center(child: Text('Vui lòng đăng nhập lại.'))
              : Form(
                  key: form,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (busy) const LinearProgressIndicator(),
                      if (error != null) _notice(error!, warning: true),
                      if (immutable)
                        _notice(
                          'Đã có đơn vé: giữ nguyên giờ, giá và sân con. Có thể đổi mô tả, sức chứa phù hợp hoặc dừng bán.',
                        ),
                      _apiSection('Thông tin sự kiện', [
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'tournament-venue-${venues.length}-$venue',
                          ),
                          initialValue: venue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Cơ sở *',
                          ),
                          items: [
                            for (final v in venues)
                              DropdownMenuItem(
                                value: v.id,
                                child: Text(
                                  v.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: locked || widget.event != null
                              ? null
                              : (v) => setState(() {
                                  venue = v;
                                  courts.clear();
                                }),
                        ),
                        TextFormField(
                          key: const Key('api-tournament-title'),
                          controller: title,
                          enabled: !locked,
                          maxLength: 150,
                          decoration: const InputDecoration(
                            labelText: 'Tên sự kiện *',
                          ),
                          validator: (s) => (s?.trim().length ?? 0) < 3
                              ? 'Nhập ít nhất 3 ký tự'
                              : null,
                        ),
                        TextFormField(
                          key: const Key('api-tournament-description'),
                          controller: description,
                          enabled: !locked,
                          maxLength: 2000,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: 'Mô tả / thể thức *',
                          ),
                          validator: (s) => (s?.trim().length ?? 0) < 10
                              ? 'Nhập ít nhất 10 ký tự'
                              : null,
                        ),
                      ]),
                      _apiSection('Thời gian & sân tổ chức', [
                        OutlinedButton(
                          onPressed: locked || immutable
                              ? null
                              : () async {
                                  final first = BookingSync.today();
                                  final last = first.add(
                                    const Duration(days: 90),
                                  );
                                  final initial = day.isBefore(first)
                                      ? first
                                      : day.isAfter(last)
                                      ? last
                                      : day;
                                  final value = await showDatePicker(
                                    context: context,
                                    initialDate: initial,
                                    firstDate: first,
                                    lastDate: last,
                                  );
                                  if (value != null && mounted) {
                                    setState(() => day = value);
                                  }
                                },
                          child: Text('Ngày: ${bookingDate(day)}'),
                        ),
                        DropdownButtonFormField<int>(
                          initialValue: slot,
                          decoration: const InputDecoration(
                            labelText: 'Giờ bắt đầu',
                          ),
                          items: [
                            for (var i = 0; i < 48; i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text(
                                  '${(i ~/ 2).toString().padLeft(2, '0')}:${i.isEven ? '00' : '30'}',
                                ),
                              ),
                          ],
                          onChanged: locked || immutable
                              ? null
                              : (v) => setState(() => slot = v!),
                        ),
                        DropdownButtonFormField<int>(
                          initialValue: minutes,
                          decoration: const InputDecoration(
                            labelText: 'Thời lượng',
                          ),
                          items: [
                            for (var i = 30; i <= 240; i += 30)
                              DropdownMenuItem(
                                value: i,
                                child: Text('$i phút'),
                              ),
                          ],
                          onChanged: locked || immutable
                              ? null
                              : (v) => setState(() => minutes = v!),
                        ),
                        for (final c in choices)
                          CheckboxListTile(
                            value: courts.contains(c.id),
                            onChanged: locked || immutable
                                ? null
                                : (v) => setState(() {
                                    if (v == true) {
                                      courts.add(c.id);
                                    } else {
                                      courts.remove(c.id);
                                    }
                                  }),
                            title: Text(c.name),
                          ),
                        const Text(
                          'Khung giờ tổ chức được khóa trên lịch sân. Buổi nửa giờ sẽ giữ cả ô giờ bao phủ để tránh đặt trùng.',
                        ),
                      ]),
                      _apiSection('Vé & hiển thị', [
                        TextFormField(
                          key: const Key('api-tournament-capacity'),
                          controller: capacity,
                          enabled: !locked,
                          keyboardType: TextInputType.number,
                          maxLength: 3,
                          decoration: const InputDecoration(
                            labelText: 'Sức chứa (1–32 đội)',
                          ),
                          validator: (s) {
                            final n = int.tryParse(s ?? '');
                            return n == null || n < 1 || n > 32
                                ? 'Nhập từ 1 đến 32'
                                : null;
                          },
                        ),
                        TextFormField(
                          key: const Key('api-tournament-price'),
                          controller: price,
                          enabled: !locked && !immutable,
                          keyboardType: TextInputType.number,
                          maxLength: 7,
                          decoration: const InputDecoration(
                            labelText: 'Lệ phí mỗi đội (VND)',
                          ),
                          validator: (s) {
                            final n = int.tryParse(s ?? '');
                            return n == null ||
                                    n < 10000 ||
                                    n > 1000000 ||
                                    n % 1000 != 0
                                ? 'Giá 10.000–1.000.000đ, bội số 1.000'
                                : null;
                          },
                        ),
                        SwitchListTile(
                          value: active,
                          onChanged: locked
                              ? null
                              : (v) => setState(() => active = v),
                          title: const Text('Hiển thị và bán vé'),
                        ),
                        const Text(
                          'Một suất đăng ký cho một đội. Dừng bán không tự hủy vé đã mua. Chỉ công bố tại cơ sở đã được duyệt và đang mở.',
                        ),
                      ]),
                      _button(
                        pending == null
                            ? 'Lưu sự kiện'
                            : 'Thử lại sự kiện đã gửi',
                        busy ? null : save,
                        key: const Key('api-tournament-event-save'),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
