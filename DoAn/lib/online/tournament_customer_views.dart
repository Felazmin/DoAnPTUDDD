part of '../screens/customer_social_screen.dart';

class ServerTournamentVenueEvents extends StatefulWidget {
  const ServerTournamentVenueEvents({
    super.key,
    required this.session,
    this.venueId,
  });
  final DemoSession session;
  final String? venueId;
  @override
  State<ServerTournamentVenueEvents> createState() =>
      _ServerTournamentVenueEventsState();
}

class _ServerTournamentVenueEventsState
    extends State<ServerTournamentVenueEvents> {
  LiveRefreshBinding? _live;
  late DateTime day = BookingSync.today();
  List<Map<String, dynamic>> items = [];
  String? error;
  bool busy = false;
  Timer? poll;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'tournaments', 'catalog'},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(load());
    });
    poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        unawaited(load());
      }
    });
  }

  @override
  void dispose() {
    _live?.dispose();
    poll?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final sync = widget.session.bookingSync!;
      final next = await sync.api.tournamentEvents(
        widget.venueId == null ? null : sync.serverVenueId(widget.venueId!),
        day,
      );
      if (mounted) {
        setState(() {
          items = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: _apiHeader(
      'Đăng ký giải đấu',
      actions: [
        IconButton(
          tooltip: 'Đăng ký giải đấu đã mua',
          onPressed: () =>
              _push(context, ServerTournamentTickets(session: widget.session)),
          icon: const Icon(Icons.confirmation_number_outlined),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(
            children: [
              IconButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(
                          () => day = day.subtract(const Duration(days: 1)),
                        );
                        unawaited(load());
                      },
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final value = await showDatePicker(
                            context: context,
                            initialDate: day,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100, 12, 31),
                          );
                          if (value != null && mounted) {
                            setState(() => day = value);
                            await load();
                          }
                        },
                  child: Text(bookingDate(day)),
                ),
              ),
              IconButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() => day = day.add(const Duration(days: 1)));
                        unawaited(load());
                      },
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) _notice(error!, warning: true),
          if (items.isEmpty && !busy)
            _notice('Chưa có sự kiện giải đấu tại sân trong ngày đã chọn.'),
          for (final e in items)
            _apiSection(e['title'] as String, [
              _apiEventPhoto(widget.session, e),
              Text(e['venueName'] as String),
              Text(_apiTime(e)),
              Text((e['courts'] as List).map((c) => c['name']).join(', ')),
              Text(
                'Còn ${e['remaining']} suất đội · ${bookingMoney(e['price'] as int)}/đội',
                style: const TextStyle(
                  color: AppColors.darkGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
              _button(
                'Xem chi tiết sự kiện',
                () => _push(
                  context,
                  ServerTournamentEventDetail(
                    session: widget.session,
                    id: e['id'] as String,
                  ),
                ),
              ),
            ]),
        ],
      ),
    ),
  );
}

class ServerTournamentEventDetail extends StatefulWidget {
  const ServerTournamentEventDetail({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<ServerTournamentEventDetail> createState() =>
      _ServerTournamentEventDetailState();
}

class _ServerTournamentEventDetailState
    extends State<ServerTournamentEventDetail> {
  Map<String, dynamic>? data;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(load());
    });
  }

  Future<void> load() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final next = await widget.session.bookingSync!.api.tournamentEvent(
        widget.id,
      );
      if (mounted) setState(() => data = next);
    } catch (e) {
      if (mounted) setState(() => error = _apiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> buy() async {
    final s = widget.session;
    if (s.bookingSync!.user == null) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => AuthScreen(session: s)),
      );
    }
    if (!mounted) return;
    if (s.bookingSync!.user?.role != 'customer') {
      _error(context, 'Đăng nhập tài khoản khách hàng để đăng ký đội.');
      return;
    }
    await load();
    if (!mounted || data == null || data!['canBuy'] != true) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerTournamentCheckout(session: s, event: data!),
      ),
    );
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: _apiHeader('Chi tiết sự kiện'),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) _notice(error!, warning: true),
          if (data case final e?) ...[
            _apiEventPhoto(widget.session, e, height: 190),
            _apiSection(e['title'] as String, [
              _apiRow('Thời gian', _apiTime(e)),
              _apiRow('Địa điểm', e['venueName'] as String),
              Text(e['venueAddress'] as String),
              _apiRow(
                'Sân tổ chức',
                (e['courts'] as List).map((c) => c['name']).join(', '),
              ),
              _apiRow('Suất đội còn lại', '${e['remaining']}'),
              _apiRow('Lệ phí mỗi đội', bookingMoney(e['price'] as int)),
            ]),
            if (widget.session.bookingSync!.user != null)
              _button(
                'Lịch đấu, kết quả & xếp hạng',
                () => _push(
                  context,
                  ServerTournamentMatches(
                    session: widget.session,
                    eventId: widget.id,
                  ),
                ),
              ),
            _apiSection('Hình thức tham gia', [
              Text(e['description'] as String),
              const Text(
                'Đăng ký theo đội, khai báo đồng đội và trình độ. Có mặt trước giờ thi đấu 30 phút.',
              ),
            ]),
            _apiSection('Điều lệ & điều khoản', [
              const Text(
                'Mỗi đăng ký giữ một suất đội; lệ phí áp dụng cho cả đội. Đọc điều lệ trước khi đăng ký.',
              ),
              const Text(
                'Có mặt trước 30 phút, mang trang phục và dụng cụ phù hợp. Vé chỉ có giá trị tại sự kiện đã chọn.',
              ),
              const Text(
                'Hạn gửi chứng từ tối đa 15 phút và trước giờ bắt đầu; quá hạn sẽ tự hủy và trả chỗ. Gửi chứng từ sẽ chờ ban tổ chức xác nhận.',
              ),
              const Text(
                'Có thể yêu cầu hủy khi còn ít nhất 24 giờ và chưa check-in. Yêu cầu cần được chủ sân duyệt; hoàn tiền được ghi nhận riêng sau khi đã trả cho khách.',
              ),
            ]),
            _button(
              'Đăng ký đội',
              e['canBuy'] == true && !busy ? buy : null,
              key: const Key('api-tournament-buy'),
            ),
          ],
        ],
      ),
    ),
  );
}

class ServerTournamentCheckout extends StatefulWidget {
  const ServerTournamentCheckout({
    super.key,
    required this.session,
    required this.event,
  });
  final DemoSession session;
  final Map<String, dynamic> event;
  @override
  State<ServerTournamentCheckout> createState() =>
      _ServerTournamentCheckoutState();
}

class _ServerTournamentCheckoutState extends State<ServerTournamentCheckout> {
  late final sync = widget.session.bookingSync!,
      actor = sync.user?.id,
      epoch = sync.sessionEpoch;
  bool get same =>
      actor != null &&
      actor == sync.user?.id &&
      epoch == sync.sessionEpoch &&
      sync.user?.role == 'customer';
  late final name = TextEditingController(text: sync.user?.name ?? ''),
      phone = TextEditingController(text: sync.user?.phone ?? '');
  final note = TextEditingController();
  final form = GlobalKey<FormState>();
  final team = TextEditingController(),
      partner = TextEditingController(),
      year = TextEditingController(),
      email = TextEditingController();
  String skill = '3.5';
  final int quantity = 1;
  bool consent = false, busy = false;
  String? error;
  Map<String, Object?>? pending;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    for (final c in [team, partner, year, email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> send() async {
    if (!same || busy) return;
    if (pending == null) {
      final birthYear = int.tryParse(year.text.trim());
      final valid =
          name.text.trim().length >= 2 &&
          name.text.trim().length <= 60 &&
          RegExp(r'^0[35789]\d{8}$').hasMatch(phone.text.trim()) &&
          team.text.trim().length >= 2 &&
          team.text.trim().length <= 60 &&
          partner.text.trim().length >= 2 &&
          partner.text.trim().length <= 60 &&
          birthYear != null &&
          birthYear >= 1900 &&
          birthYear <= DateTime.now().year &&
          email.text.trim().length <= 120 &&
          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim());
      final visibleValid = form.currentState!.validate();
      if (!valid || !visibleValid) {
        setState(
          () => error = 'Điền đủ họ tên, điện thoại, đội, đồng đội, năm sinh và email hợp lệ.',
        );
        return;
      }
      if (!consent) {
        setState(() => error = 'Vui lòng đồng ý điều khoản đăng ký đội.');
        return;
      }
      pending = {
        'requestId': const Uuid().v4(),
        'eventId': widget.event['id'],
        'quantity': quantity,
        'contactName': name.text.trim(),
        'contactPhone': phone.text.trim(),
        'note': note.text.trim(),
        'consent': true,
        'teamName': team.text.trim(),
        'partnerName': partner.text.trim(),
        'birthYear': birthYear,
        'email': email.text.trim(),
        'skillLevel': skill,
        'acceptedTerms': true,
        'expectedTotal': widget.event['price'],
      };
    }
    setState(() => busy = true);
    try {
      final result = await sync.api.tournamentBuy(pending!);
      if (mounted && same) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ServerTournamentOrderDetail(
              session: widget.session,
              id: result['id'] as String,
            ),
          ),
        );
      }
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: _background,
        appBar: _apiHeader('Thông tin đăng ký'),
        body: !same
            ? const Center(child: Text('Vui lòng đăng nhập lại.'))
            : Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _apiSection(widget.event['title'] as String, [
                      Text(widget.event['venueName'] as String),
                      Text(_apiTime(widget.event)),
                      _apiRow(
                        'Tổng thanh toán',
                        bookingMoney(widget.event['price'] as int),
                      ),
                    ]),
                    if (error != null) _notice(error!, warning: true),
                    if (busy) const LinearProgressIndicator(),
                    _apiSection('Thông tin người mua', [
                      TextFormField(
                        key: const Key('api-tournament-name'),
                        controller: name,
                        enabled: !busy && pending == null,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          labelText: 'Họ và tên *',
                        ),
                        validator: (v) => (v?.trim().length ?? 0) < 2
                            ? 'Nhập họ và tên'
                            : null,
                      ),
                      TextFormField(
                        key: const Key('api-tournament-phone'),
                        controller: phone,
                        enabled: !busy && pending == null,
                        maxLength: 10,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Số điện thoại *',
                        ),
                        validator: (v) =>
                            RegExp(r'^0[35789]\d{8}$').hasMatch(v ?? '')
                            ? null
                            : 'Nhập số điện thoại Việt Nam hợp lệ',
                      ),
                      TextFormField(
                        controller: note,
                        enabled: !busy && pending == null,
                        maxLength: 300,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Ghi chú cho sân',
                        ),
                      ),
                    ]),
                    _apiSection('Thông tin đội & điều lệ', [
                      Text(widget.event['description'] as String? ?? ''),
                      const Text(
                        'Có mặt trước 30 phút. Yêu cầu hủy trước ít nhất 24 giờ và chờ duyệt; hoàn phí được ghi nhận riêng.',
                      ),
                      for (final field in [
                        (team, 'Tên đội', 'team'),
                        (partner, 'Tên đồng đội', 'partner'),
                      ])
                        TextFormField(
                          key: Key('api-tournament-${field.$3}'),
                          controller: field.$1,
                          enabled: !busy && pending == null,
                          maxLength: 60,
                          decoration: InputDecoration(
                            labelText: '${field.$2} *',
                          ),
                          validator: (v) => (v?.trim().length ?? 0) < 2
                              ? 'Nhập ít nhất 2 ký tự'
                              : null,
                        ),
                      TextFormField(
                        key: const Key('api-tournament-year'),
                        controller: year,
                        enabled: !busy && pending == null,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Năm sinh *',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null ||
                                  n < 1900 ||
                                  n > DateTime.now().year
                              ? 'Năm sinh không hợp lệ'
                              : null;
                        },
                      ),
                      TextFormField(
                        key: const Key('api-tournament-email'),
                        controller: email,
                        enabled: !busy && pending == null,
                        maxLength: 120,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email nhận xác nhận *',
                        ),
                        validator: (v) =>
                            RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                .hasMatch(v?.trim() ?? '')
                            ? null
                            : 'Email không hợp lệ',
                      ),
                      const Text('Trình độ hiện tại'),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final value in ['3.0', '3.5', '4.0'])
                            ChoiceChip(
                              label: Text(value),
                              selected: skill == value,
                              onSelected: busy || pending != null
                                  ? null
                                  : (_) => setState(() => skill = value),
                            ),
                        ],
                      ),
                    ]),
                    CheckboxListTile(
                      key: const Key('api-tournament-consent'),
                      value: consent,
                      onChanged: busy || pending != null
                          ? null
                          : (v) => setState(() => consent = v ?? false),
                      title: const Text(
                        'Tôi đồng ý điều khoản sự kiện và chính sách hủy vé.',
                      ),
                    ),
                    _notice(
                      'Sau khi tạo đơn, hạn gửi chứng từ tối đa 15 phút và trước giờ bắt đầu. Cần tải ảnh rồi bấm Hoàn thành gửi chứng từ. Thanh toán do ban tổ chức xác nhận.',
                    ),
                    _button(
                      pending == null
                          ? 'Tiếp tục thanh toán'
                          : 'Thử lại đơn đã gửi',
                      busy ? null : send,
                      key: const Key('api-tournament-purchase'),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}

class ServerTournamentTickets extends StatefulWidget {
  const ServerTournamentTickets({
    super.key,
    required this.session,
    this.manage = false,
  });
  final DemoSession session;
  final bool manage;
  @override
  State<ServerTournamentTickets> createState() =>
      _ServerTournamentTicketsState();
}

class _ServerTournamentTicketsState extends State<ServerTournamentTickets>
    with _PrivateSocial<ServerTournamentTickets> {
  @override
  DemoSession get session => widget.session;
  int page = 1, total = 0;
  String filter = "all";
  @override
  bool busy = false;
  String? error;
  List<Map<String, dynamic>> items = [];
  @override
  Future<void> load() async {
    if (!same || busy) return;
    setState(() => busy = true);
    try {
      final result = await sync.api.tournamentOrders(page, state: filter);
      if (mounted && same) {
        setState(() {
          items = (result['items'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
          error = null;
        });
      }
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && [401, 403, 404].contains(e.status)) {
            items = [];
          }
        });
        if (e is OnlineFailure && e.status == 401) sync.clear();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => Scaffold(
      backgroundColor: _background,
      appBar: _apiHeader(
        widget.manage
            ? 'Đăng ký giải đấu · Quản lý'
            : 'Đăng ký giải đấu đã mua',
      ),
      body: !same
          ? const Center(
              child: Text('Vui lòng đăng nhập để xem đăng ký giải đấu.'),
            )
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: filter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Lọc đăng ký giải đấu',
                    ),
                    items: [
                      for (final entry in const {
                        'all': 'Tất cả',
                        'pending': 'Chờ xác nhận tiền',
                        'attended': 'Đã tham gia',
                        'expired': 'Hết hạn',
                        'cancelled': 'Đã hủy',
                      }.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) {
                            setState(() {
                              filter = value!;
                              page = 1;
                            });
                            unawaited(load());
                          },
                  ),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) _notice(error!, warning: true),
                  if (items.isEmpty && !busy)
                    _notice('Chưa có đăng ký giải đấu.'),
                  for (final o in items)
                    _apiSection(o['eventTitle'] as String, [
                      Text(
                        _apiStatus(o),
                        style: const TextStyle(
                          color: AppColors.darkGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(o['venueName'] as String),
                      Text(_apiTime(o)),
                      Text(
                        '1 suất đội (2 người) · ${bookingMoney(o['total'] as int)}',
                      ),
                      _button(
                        'Xem chi tiết',
                        () =>
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ServerTournamentOrderDetail(
                                  session: session,
                                  id: o['id'] as String,
                                ),
                              ),
                            ).then((_) {
                              if (mounted) unawaited(load());
                            }),
                      ),
                    ]),
                  _apiPages(page, total, busy, (p) {
                    page = p;
                    unawaited(load());
                  }),
                ],
              ),
            ),
    ),
  );
}

class ServerTournamentOrderDetail extends StatefulWidget {
  const ServerTournamentOrderDetail({
    super.key,
    required this.session,
    required this.id,
    this.picker,
  });
  final DemoSession session;
  final String id;
  final Future<PickedMedia?> Function(bool)? picker;
  @override
  State<ServerTournamentOrderDetail> createState() =>
      _ServerTournamentOrderDetailState();
}

class _ServerTournamentOrderDetailState
    extends State<ServerTournamentOrderDetail>
    with _PrivateSocial<ServerTournamentOrderDetail> {
  @override
  DemoSession get session => widget.session;
  Map<String, dynamic>? data;
  @override
  bool busy = false;
  String? error;
  Map<String, Object?>? pending;
  String? operation;
  PickedMedia? pendingFile;
  String? fileId, fileRevision;
  Timer? tick;
  final elapsed = Stopwatch();
  DateTime serverBase = DateTime.now().toUtc();
  void applyData(Map<String, dynamic> value) {
    data = value;
    serverBase =
        DateTime.tryParse(value['serverNow'] as String? ?? '')?.toUtc() ??
        DateTime.now().toUtc();
    elapsed
      ..reset()
      ..start();
  }

  Duration get remaining => data == null
      ? Duration.zero
      : DateTime.parse(data!['deadline'] as String)
            .toUtc()
            .difference(serverBase.add(elapsed.elapsed));
  String get countdown {
    final n = remaining.inSeconds.clamp(0, 99999);
    return '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          same &&
          ModalRoute.of(context)?.isCurrent == true &&
          data?['canUpload'] == true) {
        setState(() {});
        if (remaining <= Duration.zero) unawaited(load());
      }
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Future<void> load() async {
    if (!same || busy || pending != null || pendingFile != null) return;
    setState(() => busy = true);
    try {
      final result = await sync.api.tournamentOrder(widget.id);
      if (mounted && same) {
        setState(() {
          applyData(result);
          error = null;
        });
      }
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && [401, 403, 404].contains(e.status)) {
            data = null;
          }
        });
        if (e is OnlineFailure && e.status == 401) sync.clear();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> upload() async {
    if (!same || busy || data == null) return;
    try {
      if (pendingFile == null) {
        final file = await (widget.picker ?? pickServerMedia)(false);
        if (!mounted || !same || file == null) return;
        if (file.bytes.length > 400000) {
          setState(() => error = 'Ảnh chứng từ tối đa 400.000 byte.');
          return;
        }
        pendingFile = file;
        fileId = const Uuid().v4();
        fileRevision = data!['revision'] as String;
      }
      setState(() => busy = true);
      final result = await sync.api.tournamentUploadProof(
        widget.id,
        fileId!,
        fileRevision!,
        pendingFile!.name,
        pendingFile!.bytes,
      );
      if (mounted && same) {
        setState(() {
          applyData(result['order'] as Map<String, dynamic>);
          pendingFile = null;
          fileId = null;
          error = null;
        });
      }
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && !e.uncertain) {
            pendingFile = null;
            fileId = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> act(
    String path, {
    String note = '',
    bool approve = false,
    String code = '',
    String method = '',
    String reference = '',
    String? proof,
  }) async {
    if (!same || busy || data == null) return;
    pending ??= {
      'requestId': const Uuid().v4(),
      'revision': data!['revision'],
      'note': note,
      'approve': approve,
      'code': code,
      'method': method,
      'reference': reference,
      'proofId': proof,
    };
    operation ??= path;
    setState(() => busy = true);
    try {
      final result = await sync.api.tournamentAction(
        widget.id,
        operation!,
        pending!,
      );
      if (mounted && same) {
        setState(() {
          applyData(result);
          pending = null;
          operation = null;
          error = null;
        });
      }
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            operation = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> noteAction(
    String path,
    String title, {
    bool approve = false,
  }) async {
    final value = await _socialInput(context, title, 'Nhận xét / lý do *');
    if (value != null && mounted && same) {
      await act(path, note: value, approve: approve);
    }
  }

  Future<void> refund() async {
    final answer = await _socialInput(
      context,
      'Ghi nhận tiền đã hoàn',
      'Mã đối chiếu / biên nhận *',
      maximum: 100,
    );
    if (answer == null || !mounted || !same) return;
    final method = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hình thức đã hoàn'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cash'),
            child: const Text('Tiền mặt'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'transfer'),
            child: const Text('Chuyển khoản'),
          ),
        ],
      ),
    );
    if (method != null && mounted && same) {
      await act('refund', method: method, reference: answer);
    }
  }

  Future<void> checkin() async {
    final code = await _socialInput(
      context,
      'Đối chiếu mã QR của khách',
      'Dán mã QR đầy đủ từ vé',
      minimum: 20,
      maximum: 180,
    );
    if (code != null && mounted && same) await act('check-in', code: code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: _background,
        appBar: _apiHeader('Chi tiết đăng ký giải đấu'),
        body: !same
            ? const Center(child: Text('Phiên đăng nhập đã thay đổi.'))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (error != null) _notice(error!, warning: true),
                    if (pending != null)
                      _button(
                        'Thử lại thao tác đã gửi',
                        busy ? null : () => act(operation!),
                        key: const Key('api-tournament-retry'),
                      ),
                    if (pendingFile != null)
                      _button('Thử lại tải ảnh đã chọn', busy ? null : upload),
                    if (data case final o?) ...[
                      _apiSection(o['eventTitle'] as String, [
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => _push(
                                  context,
                                  ServerSupportForm(
                                    session: widget.session,
                                    referenceKind: 'tournament',
                                    referenceId: o['id'] as String,
                                  ),
                                ),
                          child: const Text('Yêu cầu hỗ trợ'),
                        ),
                        Text(
                          _apiStatus(o),
                          style: const TextStyle(
                            fontSize: 18,
                            color: AppColors.darkGreen,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(o['venueName'] as String),
                        Text(o['venueAddress'] as String),
                        Text(_apiTime(o)),
                        _apiRow('Tên đội', '${o['teamName'] ?? ''}'),
                        _apiRow('Đồng đội', '${o['partnerName'] ?? ''}'),
                        _apiRow('Trình độ', '${o['skillLevel'] ?? ''}'),
                        _apiRow('Năm sinh', '${o['birthYear'] ?? ''}'),
                        _apiRow('Email', '${o['email'] ?? ''}'),
                        _button(
                          'Lịch đấu, kết quả & xếp hạng',
                          () => _push(
                            context,
                            ServerTournamentMatches(
                              session: session,
                              eventId: o['eventId'] as String,
                            ),
                          ),
                        ),
                        _apiRow('Người mua', o['contactName'] as String),
                        _apiRow('Điện thoại', o['contactPhone'] as String),
                        _apiRow('Tổng tiền', bookingMoney(o['total'] as int)),
                        Text('Mã đơn: ${o['id']}'),
                      ]),
                      if (o['canUpload'] == true) ...[
                        _apiSection('Hoàn tất gửi chứng từ trong', [
                          Text(
                            countdown,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: AppColors.darkGreen,
                            ),
                          ),
                          const Text(
                            'Liên hệ ban tổ chức tại sân để nhận thông tin thanh toán trước khi gửi chứng từ.',
                          ),
                        ]),
                        _notice(
                          'Hạn gửi: ${_apiClock(_apiVn(o['deadline']))} ngày ${bookingDate(_apiVn(o['deadline']))}. Cần tải ảnh rồi bấm Hoàn thành gửi chứng từ; chỉ tải ảnh vẫn có thể hết hạn.',
                        ),
                        _button(
                          'Tải ảnh chứng từ',
                          busy || pending != null || pendingFile != null
                              ? null
                              : upload,
                          key: const Key('api-tournament-upload'),
                        ),
                        if (o['draftProofId'] != null)
                          _button(
                            'Hoàn thành gửi chứng từ',
                            busy || pending != null || pendingFile != null
                                ? null
                                : () => act(
                                    'submit-proof',
                                    proof: o['draftProofId'] as String,
                                  ),
                            key: const Key('api-tournament-submit-proof'),
                          ),
                      ],
                      if (o['cancelled'] == true)
                        _notice(
                          o['expired'] == true
                              ? 'Vé đã tự hủy do hết hạn; chỗ đã được trả lại. Không thể khôi phục đơn này.'
                              : 'Vé đã hủy; việc hoàn tiền được ghi nhận riêng.',
                          warning: true,
                        ),
                      if (o['paymentState'] == 'pending')
                        _notice(
                          'Đã gửi chứng từ, đang chờ ban tổ chức đối chiếu. Chưa xác nhận đã thanh toán.',
                        ),
                      if ((o['reviewNote'] as String? ?? '').isNotEmpty)
                        _notice('Phản hồi: ${o['reviewNote']}'),
                      if (o['qr'] case final String qr)
                        _apiSection('Mã vé đã xác nhận', [
                          Center(child: QrImageView(data: qr, size: 180)),
                          TextButton(
                            onPressed: () =>
                                Clipboard.setData(ClipboardData(text: qr)),
                            child: const Text('Sao chép mã vé để đối chiếu'),
                          ),
                        ]),
                      if (o['checkedInAt'] != null)
                        _notice('Đã check-in tại sân.'),
                      if ((o['proofFiles'] as List? ?? []).isNotEmpty)
                        _apiSection('Chứng từ của đơn', [
                          for (final f
                              in (o['proofFiles'] as List)
                                  .cast<Map<String, dynamic>>())
                            TextButton.icon(
                              onPressed: () => _push(
                                context,
                                _TournamentProofViewer(
                                  session: session,
                                  id: f['id'] as String,
                                  name: f['fileName'] as String,
                                ),
                              ),
                              icon: const Icon(Icons.receipt_long),
                              label: Text(
                                '${f['fileName']} · ${f['submittedAt'] == null ? 'Chưa gửi' : 'Đã gửi'}',
                              ),
                            ),
                        ]),
                      if (pending == null && pendingFile == null) ...[
                        if (o['canReviewPayment'] == true)
                          _apiSection('Đối chiếu thanh toán', [
                            const Text(
                              'Chỉ xác nhận sau khi đã đối chiếu và thực nhận tiền. Đây không phải xác minh ngân hàng tự động.',
                            ),
                            _button(
                              'Xác nhận đã nhận tiền',
                              busy
                                  ? null
                                  : () => noteAction(
                                      'payment-review',
                                      'Xác nhận thanh toán',
                                      approve: true,
                                    ),
                              key: const Key('api-tournament-approve-payment'),
                            ),
                            _button(
                              'Yêu cầu bổ sung chứng từ',
                              busy
                                  ? null
                                  : () => noteAction(
                                      'payment-review',
                                      'Từ chối chứng từ',
                                    ),
                            ),
                          ]),
                        if (o['canRequestCancellation'] == true)
                          _button(
                            'Yêu cầu hủy vé',
                            busy
                                ? null
                                : () => noteAction(
                                    'cancellation',
                                    'Yêu cầu hủy vé',
                                  ),
                            key: const Key('api-tournament-cancel'),
                          ),
                        if (o['canReviewCancellation'] == true)
                          _apiSection('Yêu cầu hủy vé', [
                            Text(o['cancelReason'] as String),
                            _button(
                              'Duyệt hủy và trả chỗ',
                              busy
                                  ? null
                                  : () => noteAction(
                                      'cancellation-review',
                                      'Duyệt hủy vé',
                                      approve: true,
                                    ),
                            ),
                            _button(
                              'Từ chối hủy',
                              busy
                                  ? null
                                  : () => noteAction(
                                      'cancellation-review',
                                      'Từ chối hủy',
                                    ),
                            ),
                          ]),
                        if (o['canCheckIn'] == true)
                          _button(
                            'Đối chiếu QR & check-in',
                            busy ? null : checkin,
                            key: const Key('api-tournament-check-in'),
                          ),
                        if (o['canRefund'] == true)
                          _button(
                            'Ghi nhận tiền đã hoàn',
                            busy ? null : refund,
                            key: const Key('api-tournament-refund'),
                          ),
                      ],
                      if ((o['refundAmount'] as int? ?? 0) > 0)
                        _apiSection('Thông tin hoàn tiền', [
                          _apiRow(
                            'Số tiền cần hoàn',
                            bookingMoney(o['refundAmount'] as int),
                          ),
                          Text(
                            o['refundedAt'] != null
                                ? 'Đã ghi nhận hoàn tiền · ${o['refundReference']}'
                                : 'Chưa ghi nhận tiền đã hoàn',
                          ),
                        ]),
                      _button(
                        'Về danh sách đăng ký giải đấu',
                        () => _push(
                          context,
                          ServerTournamentTickets(
                            session: session,
                            manage: sync.user?.role != 'customer',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    ),
  );
}

class _TournamentProofViewer extends StatefulWidget {
  const _TournamentProofViewer({
    required this.session,
    required this.id,
    required this.name,
  });
  final DemoSession session;
  final String id, name;
  @override
  State<_TournamentProofViewer> createState() => _TournamentProofViewerState();
}

class _TournamentProofViewerState extends State<_TournamentProofViewer> {
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  late final future = widget.session.bookingSync!.api.tournamentReadProof(
    widget.id,
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => Scaffold(
      appBar: _apiHeader(widget.name),
      body:
          actor == null ||
              actor != widget.session.bookingSync!.user?.id ||
              epoch != widget.session.bookingSync!.sessionEpoch
          ? const Center(child: Text('Phiên đăng nhập đã thay đổi.'))
          : FutureBuilder<Uint8List>(
              future: future,
              builder: (ctx, s) {
                if (s.hasError) return Center(child: Text(_apiError(s.error!)));
                if (!s.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return InteractiveViewer(
                  child: Center(
                    child: Image.memory(
                      s.data!,
                      cacheWidth: 1400,
                      errorBuilder: (_, _, _) =>
                          const Text('Không đọc được ảnh chứng từ.'),
                    ),
                  ),
                );
              },
            ),
    ),
  );
}
