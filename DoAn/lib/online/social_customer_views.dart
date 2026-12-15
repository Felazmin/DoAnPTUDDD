part of '../screens/customer_social_screen.dart';

Widget _apiSection(String title, List<Widget> children) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  ),
);
AppBar _apiHeader(String title, {List<Widget>? actions}) => AppBar(
  toolbarHeight: 96,
  title: Text(title, maxLines: 2),
  actions: actions,
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
);
Widget _apiEventPhoto(
  DemoSession session,
  Map<String, dynamic> event, {
  double height = 140,
}) => ClipRRect(
  borderRadius: BorderRadius.circular(8),
  child: event['coverFileId'] != null
      ? ServerMediaImage(
          session: session,
          id: event['coverFileId'] as String,
          height: height,
        )
      : Image.asset(
          venueIllustrationFor('${event['sport'] ?? 'Cầu lông'}'),
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
        ),
);
String _apiClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
Widget _apiRow(String label, String value) => Builder(
  builder: (context) => LayoutBuilder(
    builder: (context, c) =>
        MediaQuery.textScalerOf(context).scale(14) > 20 || c.maxWidth < 260
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label, style: const TextStyle(color: AppColors.muted)),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          )
        : _row(label, value),
  ),
);
DateTime _apiVn(Object? value) =>
    DateTime.parse(value as String).toUtc().add(const Duration(hours: 7));
String _apiTime(Map<String, dynamic> e) =>
    '${bookingDate(_apiVn(e['start']))} · ${_apiClock(_apiVn(e['start']))}–${_apiClock(_apiVn(e['start']).add(Duration(minutes: e['minutes'] as int)))}';
String _apiStatus(Map<String, dynamic> o) => o['cancelled'] == true
    ? (o['expired'] == true ? 'Hết hạn · Đã trả chỗ' : 'Đã hủy')
    : o['checkedInAt'] != null
    ? 'Đã tham gia'
    : o['eventEnded'] == true
    ? 'Hết hạn · Chưa sử dụng'
    : o['cancellationState'] == 'requested'
    ? 'Chờ duyệt hủy'
    : const {
            'awaiting_proof': 'Chờ gửi chứng từ',
            'pending': 'Chờ xác nhận thanh toán',
            'rejected': 'Cần bổ sung chứng từ',
            'paid': 'Đã xác nhận thanh toán',
          }[o['paymentState']] ??
          'Chưa xác định';
String _apiError(Object e) => e is OnlineFailure
    ? e.message
    : 'Chưa nhận được kết quả. Hãy thử lại cùng yêu cầu.';
Widget _apiPages(
  int page,
  int total,
  bool busy,
  ValueChanged<int> change,
) => Row(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    IconButton(
      onPressed: busy || page <= 1 ? null : () => change(page - 1),
      icon: const Icon(Icons.chevron_left),
    ),
    Flexible(
      child: Text(
        'Trang $page / ${((total + 19) ~/ 20).clamp(1, 99999)} · $total mục',
        textAlign: TextAlign.center,
      ),
    ),
    IconButton(
      onPressed: busy || page * 20 >= total ? null : () => change(page + 1),
      icon: const Icon(Icons.chevron_right),
    ),
  ],
);

mixin _PrivateSocial<T extends StatefulWidget> on State<T> {
  LiveRefreshBinding? _live;
  DemoSession get session;
  late final BookingSync sync = session.bookingSync!;
  late final String? actor;
  late final int epoch;
  Timer? poll;
  bool get same =>
      actor != null && actor == sync.user?.id && epoch == sync.sessionEpoch;
  bool get busy;
  Future<void> load();
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      sync.realtime,
      active: () =>
          mounted && same && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'social', 'tournaments'},
    );
    actor = sync.user?.id;
    epoch = sync.sessionEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && same) unawaited(load());
    });
    poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (mounted && same && ModalRoute.of(context)?.isCurrent == true) {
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
}

class ServerSocialVenueEvents extends StatefulWidget {
  const ServerSocialVenueEvents({
    super.key,
    required this.session,
    this.venueId,
  });
  final DemoSession session;
  final String? venueId;
  @override
  State<ServerSocialVenueEvents> createState() =>
      _ServerSocialVenueEventsState();
}

class _ServerSocialVenueEventsState extends State<ServerSocialVenueEvents> {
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
      scopes: const {'social', 'catalog'},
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
      final next = await sync.api.socialEvents(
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
      'Vé social',
      actions: [
        IconButton(
          tooltip: 'Vé social đã mua',
          onPressed: () =>
              _push(context, ServerSocialTickets(session: widget.session)),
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
          OutlinedButton.icon(
            onPressed: () => _push(
              context,
              EventsScreen(
                session: widget.session,
                initialKind: DemoEventKind.tournament,
              ),
            ),
            icon: const Icon(Icons.emoji_events_outlined),
            label: const Text('Giải đấu'),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) _notice(error!, warning: true),
          if (items.isEmpty && !busy)
            _notice('Chưa có sự kiện social tại sân trong ngày đã chọn.'),
          for (final e in items)
            _apiSection(e['title'] as String, [
              _apiEventPhoto(widget.session, e),
              Text(e['venueName'] as String),
              Text(_apiTime(e)),
              Text((e['courts'] as List).map((c) => c['name']).join(', ')),
              Text(
                'Còn ${e['remaining']} vé · ${bookingMoney(e['price'] as int)}/vé',
                style: const TextStyle(
                  color: AppColors.darkGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
              _button(
                'Xem chi tiết sự kiện',
                () => _push(
                  context,
                  ServerSocialEventDetail(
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

class ServerSocialEventDetail extends StatefulWidget {
  const ServerSocialEventDetail({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<ServerSocialEventDetail> createState() =>
      _ServerSocialEventDetailState();
}

class _ServerSocialEventDetailState extends State<ServerSocialEventDetail> {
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
      final next = await widget.session.bookingSync!.api.socialEvent(widget.id);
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
      _error(context, 'Đăng nhập tài khoản khách hàng để mua vé.');
      return;
    }
    await load();
    if (!mounted || data == null || data!['canBuy'] != true) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerSocialCheckout(session: s, event: data!),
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
              _apiRow('Vé còn lại', '${e['remaining']}'),
              _apiRow('Giá vé', bookingMoney(e['price'] as int)),
            ]),
            _apiSection('Hình thức tham gia', [
              Text(e['description'] as String),
              const Text(
                'Đăng ký cá nhân; ban tổ chức hỗ trợ ghép đôi và luân phiên chơi tại sân.',
              ),
            ]),
            _apiSection('Ưu đãi & điều khoản', [
              const Text(
                'Mua 2 vé trong cùng đơn được giảm 10%. Mỗi đơn tối đa 2 vé. Mỗi vé dành cho một người.',
              ),
              const Text(
                'Có mặt trước 15 phút, mang trang phục và dụng cụ phù hợp. Vé chỉ có giá trị tại sự kiện đã chọn.',
              ),
              const Text(
                'Chưa hoàn tất gửi chứng từ sau 15 phút sẽ tự hủy và trả chỗ. Gửi chứng từ sẽ chờ ban tổ chức xác nhận.',
              ),
              const Text(
                'Có thể yêu cầu hủy khi còn ít nhất 24 giờ và chưa check-in. Yêu cầu cần được chủ sân duyệt; hoàn tiền được ghi nhận riêng sau khi đã trả cho khách.',
              ),
            ]),
            _button(
              'Mua vé',
              e['canBuy'] == true && !busy ? buy : null,
              key: const Key('api-social-buy'),
            ),
          ],
        ],
      ),
    ),
  );
}

class ServerSocialCheckout extends StatefulWidget {
  const ServerSocialCheckout({
    super.key,
    required this.session,
    required this.event,
  });
  final DemoSession session;
  final Map<String, dynamic> event;
  @override
  State<ServerSocialCheckout> createState() => _ServerSocialCheckoutState();
}

class _ServerSocialCheckoutState extends State<ServerSocialCheckout> {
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
  int quantity = 1;
  bool consent = false, busy = false;
  String? error;
  Map<String, Object?>? pending;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (!same || busy) return;
    if (pending == null) {
      if (!form.currentState!.validate()) return;
      if (!consent) {
        setState(() => error = 'Vui lòng đồng ý điều khoản mua vé.');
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
        'expectedTotal': quantity == 2
            ? (widget.event['price'] as int) * 18 ~/ 10
            : widget.event['price'],
      };
    }
    setState(() => busy = true);
    try {
      final result = await sync.api.socialBuy(pending!);
      if (mounted && same) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ServerSocialOrderDetail(
              session: widget.session,
              id: result['id'] as String,
            ),
          ),
        );
      }
    } catch (e) {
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
        appBar: _apiHeader('Thông tin mua vé'),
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
                      DropdownButtonFormField<int>(
                        initialValue: quantity,
                        decoration: const InputDecoration(labelText: 'Số vé'),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('1 vé')),
                          DropdownMenuItem(
                            value: 2,
                            child: Text('2 vé · Giảm 10%'),
                          ),
                        ],
                        onChanged: busy || pending != null
                            ? null
                            : (v) => setState(() => quantity = v!),
                      ),
                      _apiRow(
                        'Tổng thanh toán',
                        bookingMoney(
                          quantity == 2
                              ? (widget.event['price'] as int) * 18 ~/ 10
                              : widget.event['price'] as int,
                        ),
                      ),
                    ]),
                    if (error != null) _notice(error!, warning: true),
                    if (busy) const LinearProgressIndicator(),
                    _apiSection('Thông tin người mua', [
                      TextFormField(
                        key: const Key('api-social-name'),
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
                        key: const Key('api-social-phone'),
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
                    CheckboxListTile(
                      key: const Key('api-social-consent'),
                      value: consent,
                      onChanged: busy || pending != null
                          ? null
                          : (v) => setState(() => consent = v ?? false),
                      title: const Text(
                        'Tôi đồng ý điều khoản sự kiện và chính sách hủy vé.',
                      ),
                    ),
                    _notice(
                      'Sau khi tạo đơn, bạn có tối đa 15 phút để tải ảnh và bấm Hoàn thành gửi chứng từ. Thanh toán do ban tổ chức xác nhận.',
                    ),
                    _button(
                      pending == null
                          ? 'Tiếp tục thanh toán'
                          : 'Thử lại đơn đã gửi',
                      busy ? null : send,
                      key: const Key('api-social-purchase'),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}

class ServerSocialTickets extends StatefulWidget {
  const ServerSocialTickets({
    super.key,
    required this.session,
    this.manage = false,
  });
  final DemoSession session;
  final bool manage;
  @override
  State<ServerSocialTickets> createState() => _ServerSocialTicketsState();
}

class _ServerSocialTicketsState extends State<ServerSocialTickets>
    with _PrivateSocial<ServerSocialTickets> {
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
      final result = await sync.api.socialOrders(page, state: filter);
      if (mounted && same) {
        setState(() {
          items = (result['items'] as List).cast<Map<String, dynamic>>();
          total = result['total'] as int;
          error = null;
        });
      }
    } catch (e) {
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
        widget.manage ? 'Vé social · Quản lý' : 'Vé social đã mua',
      ),
      body: !same
          ? const Center(child: Text('Vui lòng đăng nhập để xem vé social.'))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _push(
                      context,
                      ServerTournamentTickets(
                        session: session,
                        manage: widget.manage,
                      ),
                    ),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('Đăng ký giải đấu của tôi'),
                  ),

                  DropdownButtonFormField<String>(
                    initialValue: filter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Lọc vé social',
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
                  if (items.isEmpty && !busy) _notice('Chưa có vé social.'),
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
                        '${o['quantity']} vé · ${bookingMoney(o['total'] as int)}',
                      ),
                      _button(
                        'Xem chi tiết',
                        () =>
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ServerSocialOrderDetail(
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

class ServerSocialOrderDetail extends StatefulWidget {
  const ServerSocialOrderDetail({
    super.key,
    required this.session,
    required this.id,
    this.picker,
  });
  final DemoSession session;
  final String id;
  final Future<PickedMedia?> Function(bool)? picker;
  @override
  State<ServerSocialOrderDetail> createState() =>
      _ServerSocialOrderDetailState();
}

class _ServerSocialOrderDetailState extends State<ServerSocialOrderDetail>
    with _PrivateSocial<ServerSocialOrderDetail> {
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
      final result = await sync.api.socialOrder(widget.id);
      if (mounted && same) {
        setState(() {
          applyData(result);
          error = null;
        });
      }
    } catch (e) {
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
      final result = await sync.api.socialUploadProof(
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
      final result = await sync.api.socialAction(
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
        appBar: _apiHeader('Chi tiết vé social'),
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
                        key: const Key('api-social-retry'),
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
                                    referenceKind: 'social',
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
                        _apiRow('Số vé', '${o['quantity']}'),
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
                          key: const Key('api-social-upload'),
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
                            key: const Key('api-social-submit-proof'),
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
                                _SocialProofViewer(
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
                              key: const Key('api-social-approve-payment'),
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
                            key: const Key('api-social-cancel'),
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
                            key: const Key('api-social-check-in'),
                          ),
                        if (o['canRefund'] == true)
                          _button(
                            'Ghi nhận tiền đã hoàn',
                            busy ? null : refund,
                            key: const Key('api-social-refund'),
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
                        'Về danh sách vé social',
                        () => _push(
                          context,
                          ServerSocialTickets(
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

Future<String?> _socialInput(
  BuildContext context,
  String title,
  String label, {
  int minimum = 5,
  int maximum = 300,
}) async {
  final text = TextEditingController();
  final key = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: key,
          child: TextFormField(
            key: const Key('api-social-action-input'),
            controller: text,
            maxLines: 3,
            maxLength: maximum,
            decoration: InputDecoration(labelText: label),
            validator: (s) => (s?.trim().length ?? 0) < minimum
                ? 'Nhập ít nhất $minimum ký tự'
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          key: const Key('api-social-action-confirm'),
          onPressed: () {
            if (key.currentState!.validate()) {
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

class _SocialProofViewer extends StatefulWidget {
  const _SocialProofViewer({
    required this.session,
    required this.id,
    required this.name,
  });
  final DemoSession session;
  final String id, name;
  @override
  State<_SocialProofViewer> createState() => _SocialProofViewerState();
}

class _SocialProofViewerState extends State<_SocialProofViewer> {
  late final actor = widget.session.bookingSync!.user?.id,
      epoch = widget.session.bookingSync!.sessionEpoch;
  late final future = widget.session.bookingSync!.api.socialReadProof(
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
