part of '../screens/customer_social_screen.dart';

/// Server-owned schedules and team statistics. No bracket generation is implied.
class ServerTournamentMatches extends StatefulWidget {
  const ServerTournamentMatches({
    super.key,
    required this.session,
    required this.eventId,
  });
  final DemoSession session;
  final String eventId;
  @override
  State<ServerTournamentMatches> createState() =>
      _ServerTournamentMatchesState();
}

class _ServerTournamentMatchesState extends State<ServerTournamentMatches>
    with _PrivateSocial<ServerTournamentMatches> {
  @override
  DemoSession get session => widget.session;
  Map<String, dynamic>? data, event;
  List<Map<String, dynamic>> standings = [];
  @override
  bool busy = false;
  bool mine = false;
  String? error, pendingPath, pendingMatch;
  Map<String, Object?>? pending;
  String filter = 'all', query = '', sort = 'name';
  @override
  Future<void> load() async {
    if (!same || busy || pending != null) return;
    setState(() => busy = true);
    try {
      final values = await Future.wait([
        sync.api.tournamentMatches(widget.eventId, mine: mine),
        sync.api.tournamentEvent(widget.eventId),
        sync.api.tournamentStandings(widget.eventId),
      ]);
      if (mounted && same) {
        setState(() {
          data = values[0] as Map<String, dynamic>;
          event = values[1] as Map<String, dynamic>;
          standings = values[2] as List<Map<String, dynamic>>;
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
            event = null;
            standings = [];
          }
        });
      }
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send(String path, String? id, Map<String, Object?> body) async {
    if (!same || busy) return;
    pending ??= {'requestId': const Uuid().v4(), ...body};
    pendingPath ??= path;
    pendingMatch ??= id;
    setState(() => busy = true);
    try {
      if (pendingPath == 'create') {
        await sync.api.tournamentSaveMatch(widget.eventId, pending!);
      } else {
        await sync.api.tournamentMatchAction(
          pendingMatch!,
          pendingPath!,
          pending!,
        );
      }
      if (!mounted || !same) return;
      pending = null;
      pendingPath = null;
      pendingMatch = null;
      setState(() {
        busy = false;
        error = null;
      });
      await load();
    } catch (e) {
      if (same && e is OnlineFailure && e.status == 401) sync.clear();
      if (mounted && same) {
        setState(() {
          error = _apiError(e);
          if (e is OnlineFailure && !e.uncertain) {
            pending = null;
            pendingPath = null;
            pendingMatch = null;
            // Capabilities may have changed. Require a refreshed snapshot.
            data = null;
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> schedule([Map<String, dynamic>? match]) async {
    if (!same || busy || pending != null || event == null) return;
    final teams = (data?['teams'] as List? ?? []).cast<Map<String, dynamic>>();
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => ListenableBuilder(
        listenable: session,
        builder: (context, _) => !same
            ? const AlertDialog(content: Text('Phiên đăng nhập đã thay đổi.'))
            : _TournamentScheduleDialog(
                event: event!,
                teams: teams,
                match: match,
              ),
      ),
    );
    if (result != null && mounted && same) {
      await send(
        match == null ? 'create' : 'reschedule',
        match?['id'] as String?,
        {...result, if (match != null) 'revision': match['revision']},
      );
    }
  }

  Future<void> result(Map<String, dynamic> m, {bool correct = false}) async {
    final body = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => ListenableBuilder(
        listenable: session,
        builder: (context, _) => !same
            ? const AlertDialog(content: Text('Phiên đăng nhập đã thay đổi.'))
            : _TournamentScoreDialog(match: m, correct: correct),
      ),
    );
    if (body != null && mounted && same) {
      await send(correct ? 'correct-result' : 'result', m['id'] as String, {
        ...body,
        'revision': m['revision'],
      });
    }
  }

  Future<void> cancel(Map<String, dynamic> m) async {
    final note = await _socialInput(context, 'Hủy lịch trận', 'Lý do hủy *');
    if (note != null && mounted && same) {
      await send('cancel', m['id'] as String, {
        'revision': m['revision'],
        'note': note,
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final matches = (data?['items'] as List? ?? [])
          .cast<Map<String, dynamic>>()
          .where(
            (m) =>
                (filter == 'all' || m['state'] == filter) &&
                venueSearchText(
                  '${m['firstTeam']} ${m['secondTeam']} ${m['courtName']}',
                ).contains(venueSearchText(query)),
          );
      final stats = [...standings]
        ..sort(
          (a, b) => sort == 'name'
              ? '${a['teamName']}'.compareTo('${b['teamName']}')
              : (b[sort] as int? ?? 0).compareTo(a[sort] as int? ?? 0),
        );
      final locked = busy || pending != null;
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          backgroundColor: _background,
          appBar: _apiHeader('Lịch đấu & kết quả'),
          body: !same
              ? const Center(child: Text('Phiên đăng nhập đã thay đổi.'))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (event != null)
                        Text(
                          '${event!['title']}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      if (busy) const LinearProgressIndicator(),
                      if (error != null) _notice(error!, warning: true),
                      if (pending != null)
                        _button(
                          'Thử lại thao tác đã gửi',
                          busy
                              ? null
                              : () =>
                                    send(pendingPath!, pendingMatch, pending!),
                          key: const Key('api-tournament-match-retry'),
                        ),
                      if (data == null && !busy)
                        _button('Tải lại lịch đấu', load),
                      if (data?['canSchedule'] == true)
                        _button(
                          'Xếp lịch trận',
                          locked ? null : schedule,
                          key: const Key('api-tournament-match-add'),
                        ),
                      TextField(
                        key: const Key('api-tournament-match-search'),
                        decoration: const InputDecoration(
                          labelText: 'Tìm đội / sân',
                        ),
                        onChanged: (v) => setState(() => query = v),
                      ),
                      if (sync.user?.role == 'customer')
                        SwitchListTile(
                          title: const Text('Chỉ trận của đội tôi'),
                          value: mine,
                          onChanged: locked
                              ? null
                              : (v) {
                                  setState(() => mine = v);
                                  unawaited(load());
                                },
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final f in const {
                            'all': 'Tất cả',
                            'scheduled': 'Sắp đấu',
                            'completed': 'Đã chốt',
                            'cancelled': 'Đã hủy',
                          }.entries)
                            ChoiceChip(
                              label: Text(f.value),
                              selected: filter == f.key,
                              onSelected: (_) => setState(() => filter = f.key),
                            ),
                        ],
                      ),
                      if (data != null && matches.isEmpty)
                        _notice('Chưa có trận đấu phù hợp.'),
                      for (final m in matches)
                        _apiSection('${m['firstTeam']} – ${m['secondTeam']}', [
                          Text(
                            '${bookingDate(_apiVn(m['start']))} · ${_apiClock(_apiVn(m['start']))}–${_apiClock(_apiVn(m['end']))}',
                          ),
                          Text(
                            '${m['courtName']} · ${const {'scheduled': 'Sắp đấu', 'completed': 'Đã chốt', 'cancelled': 'Đã hủy'}[m['state']] ?? m['state']}',
                          ),
                          if (m['firstScore'] != null)
                            Text(
                              '${m['firstScore']} – ${m['secondScore']}',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          if ('${m['note'] ?? ''}'.isNotEmpty)
                            Text('${m['note']}'),
                          if (m['canReschedule'] == true)
                            _button(
                              'Đổi lịch trận',
                              locked ? null : () => schedule(m),
                            ),
                          if (m['canFinish'] == true)
                            _button(
                              'Chốt kết quả',
                              locked ? null : () => result(m),
                              key: Key('api-tournament-result-${m['id']}'),
                            ),
                          if (m['canCorrect'] == true &&
                              sync.user?.role == 'admin')
                            _button(
                              'Sửa kết quả (Admin)',
                              locked ? null : () => result(m, correct: true),
                            ),
                          if (m['canCancel'] == true)
                            TextButton(
                              onPressed: locked ? null : () => cancel(m),
                              child: const Text('Hủy trận đấu'),
                            ),
                        ]),
                      const Text(
                        'Chỉ chốt sau khi trận kết thúc và cả hai đội đã check-in. Hủy lịch trận không hủy đăng ký hoặc tự hoàn phí.',
                      ),
                      _apiSection('Thống kê đội & xếp hạng', [
                        const Text(
                          'Thống kê từ các trận đã chốt; thứ tự dưới đây theo tiêu chí bạn chọn.',
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: sort,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Sắp xếp thống kê',
                          ),
                          items: [
                            for (final e in const {
                              'name': 'Tên đội',
                              'wins': 'Số trận thắng',
                              'difference': 'Hiệu số điểm',
                            }.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged: (v) => setState(() => sort = v!),
                        ),
                        for (final s in stats)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${s['teamName']}${s['cancelled'] == true ? ' · Đã hủy đăng ký' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Đã đấu ${s['played']} · Thắng ${s['wins']} · Thua ${s['losses']}',
                                ),
                                Text(
                                  'Ghi ${s['scored']} · Nhận ${s['conceded']} · Hiệu số ${s['difference']}',
                                ),
                              ],
                            ),
                          ),
                      ]),
                    ],
                  ),
                ),
        ),
      );
    },
  );
}

class _TournamentScheduleDialog extends StatefulWidget {
  const _TournamentScheduleDialog({
    required this.event,
    required this.teams,
    this.match,
  });
  final Map<String, dynamic> event;
  final List<Map<String, dynamic>> teams;
  final Map<String, dynamic>? match;
  @override
  State<_TournamentScheduleDialog> createState() =>
      _TournamentScheduleDialogState();
}

class _TournamentScheduleDialogState extends State<_TournamentScheduleDialog> {
  final form = GlobalKey<FormState>();
  String? first, second;
  int? court;
  DateTime? start;
  @override
  void initState() {
    super.initState();
    first = widget.match?['first'] as String?;
    second = widget.match?['second'] as String?;
    court = widget.match?['courtId'] as int?;
    start = widget.match == null
        ? null
        : DateTime.parse(widget.match!['start'] as String);
  }

  @override
  Widget build(BuildContext context) {
    final eligible = widget.teams.where((t) => t['eligible'] == true).toList();
    final courts = (widget.event['courts'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    final begin = DateTime.parse(widget.event['start'] as String);
    final end = begin.add(Duration(minutes: widget.event['minutes'] as int));
    final slots = [
      for (
        var t = begin;
        !t.add(const Duration(minutes: 30)).isAfter(end);
        t = t.add(const Duration(minutes: 30))
      )
        t,
    ];
    return AlertDialog(
      title: Text(widget.match == null ? 'Xếp lịch trận' : 'Đổi lịch trận'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.match == null)
                  for (final side in [true, false])
                    DropdownButtonFormField<String>(
                      key: Key(
                        'api-tournament-match-${side ? 'first' : 'second'}',
                      ),
                      isExpanded: true,
                      initialValue: side ? first : second,
                      decoration: InputDecoration(
                        labelText: side ? 'Đội thứ nhất' : 'Đội thứ hai',
                      ),
                      items: [
                        for (final t in eligible)
                          DropdownMenuItem(
                            value: t['id'] as String,
                            child: Text(
                              '${t['teamName']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      validator: (v) => v == null || first == second
                          ? 'Chọn hai đội khác nhau đã thanh toán'
                          : null,
                      onChanged: (v) => setState(() {
                        if (side) {
                          first = v;
                        } else {
                          second = v;
                        }
                      }),
                    ),
                DropdownButtonFormField<int>(
                  key: const Key('api-tournament-match-court'),
                  initialValue: court,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sân tổ chức'),
                  items: [
                    for (final c in courts)
                      DropdownMenuItem(
                        value: c['id'] as int,
                        child: Text('${c['name']}'),
                      ),
                  ],
                  validator: (v) => v == null ? 'Chọn sân' : null,
                  onChanged: (v) => setState(() => court = v),
                ),
                DropdownButtonFormField<DateTime>(
                  key: const Key('api-tournament-match-start'),
                  initialValue: slots
                      .where((t) => start != null && t.isAtSameMomentAs(start!))
                      .firstOrNull,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Giờ bắt đầu (30 phút/trận)',
                  ),
                  items: [
                    for (final t in slots)
                      DropdownMenuItem(
                        value: t,
                        child: Text(
                          _apiClock(t.toUtc().add(const Duration(hours: 7))),
                        ),
                      ),
                  ],
                  validator: (v) => v == null ? 'Chọn giờ' : null,
                  onChanged: (v) => setState(() => start = v),
                ),
                const Text(
                  'Chỉ xếp đội đã thanh toán; máy chủ kiểm tra trùng sân và đội.',
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          key: const Key('api-tournament-schedule-confirm'),
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, <String, Object?>{
                if (widget.match == null) 'first': first,
                if (widget.match == null) 'second': second,
                'courtId': court,
                'start': start!.toUtc().toIso8601String(),
              });
            }
          },
          child: const Text('Lưu lịch'),
        ),
      ],
    );
  }
}

class _TournamentScoreDialog extends StatefulWidget {
  const _TournamentScoreDialog({required this.match, required this.correct});
  final Map<String, dynamic> match;
  final bool correct;
  @override
  State<_TournamentScoreDialog> createState() => _TournamentScoreDialogState();
}

class _TournamentScoreDialogState extends State<_TournamentScoreDialog> {
  final form = GlobalKey<FormState>();
  late final first = TextEditingController(
        text: '${widget.match['firstScore'] ?? ''}',
      ),
      second = TextEditingController(
        text: '${widget.match['secondScore'] ?? ''}',
      );
  final note = TextEditingController();
  @override
  void dispose() {
    first.dispose();
    second.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.correct ? 'Sửa kết quả (Admin)' : 'Chốt kết quả'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final side in [true, false])
              TextFormField(
                key: Key('api-tournament-score-${side ? 'first' : 'second'}'),
                controller: side ? first : second,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText:
                      '${widget.match[side ? 'firstTeam' : 'secondTeam']}',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n == null ||
                          n < 0 ||
                          n > 99 ||
                          int.tryParse(first.text) == int.tryParse(second.text)
                      ? 'Điểm 0–99, không hòa'
                      : null;
                },
              ),
            if (widget.correct)
              TextFormField(
                key: const Key('api-tournament-correction-note'),
                controller: note,
                maxLength: 300,
                decoration: const InputDecoration(
                  labelText: 'Lý do sửa kết quả *',
                ),
                validator: (v) =>
                    (v?.trim().length ?? 0) < 5 ? 'Nhập ít nhất 5 ký tự' : null,
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        key: const Key('api-tournament-score-confirm'),
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, <String, Object?>{
              'firstScore': int.parse(first.text),
              'secondScore': int.parse(second.text),
              'note': note.text.trim(),
            });
          }
        },
        child: const Text('Xác nhận'),
      ),
    ],
  );
}
