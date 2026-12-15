import 'realtime_sync.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/demo_session.dart';
import '../widgets/design.dart';
import '../booking/demo_booking.dart';
import 'booking_sync.dart';

class ServerRevenueMetric extends StatefulWidget {
  const ServerRevenueMetric({
    super.key,
    required this.session,
    required this.width,
  });
  final DemoSession session;
  final double width;
  @override
  State<ServerRevenueMetric> createState() => _ServerRevenueMetricState();
}

class _ServerRevenueMetricState extends State<ServerRevenueMetric> {
  LiveRefreshBinding? _live;
  int? net;
  bool busy = false;
  String? error;
  Timer? timer;
  String? actor;
  int? loadedEpoch;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'reports'},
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
    final sync = widget.session.bookingSync!;
    if (busy || sync.user?.owner != true) return;
    final id = sync.user!.id, epoch = sync.sessionEpoch;
    busy = true;
    try {
      final d = BookingSync.today();
      final r = await sync.api.revenue(d, d);
      if (mounted && id == sync.user?.id && epoch == sync.sessionEpoch) {
        setState(() {
          net = (r['net'] as num).toInt();
          actor = id;
          loadedEpoch = epoch;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          net = null;
          error = 'Chưa tải được';
        });
      }
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: Card(
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ServerRevenueView(session: widget.session),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Thu ròng hôm nay'),
              Text(
                actor != widget.session.bookingSync?.user?.id ||
                        loadedEpoch !=
                            widget.session.bookingSync?.sessionEpoch ||
                        net == null
                    ? error ?? 'Đang tải…'
                    : bookingMoney(net!),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const Text('Toàn bộ cơ sở · Xem báo cáo ›'),
            ],
          ),
        ),
      ),
    ),
  );
}

class ServerRevenueView extends StatefulWidget {
  const ServerRevenueView({super.key, required this.session});
  final DemoSession session;
  @override
  State<ServerRevenueView> createState() => _ServerRevenueViewState();
}

class _ServerRevenueViewState extends State<ServerRevenueView> {
  LiveRefreshBinding? _live;
  late DateTime from = DateTime(
        BookingSync.today().year,
        BookingSync.today().month,
        1,
      ),
      to = BookingSync.today();
  Map<String, dynamic>? report;
  String? reportActor;
  int? reportEpoch;
  bool busy = false;
  String? error, venue;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    _live = LiveRefreshBinding(
      widget.session.bookingSync!.realtime,
      active: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      refresh: load,
      isBusy: () => busy,
      scopes: const {'reports'},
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
    final sync = widget.session.bookingSync!;
    if (busy || sync.user?.can('reports') != true) return;
    final actor = sync.user!.id, epoch = sync.sessionEpoch;
    setState(() => busy = true);
    try {
      if (sync.user!.employee) await sync.refresh();
      final data = await sync.api.revenue(from, to, venue);
      if (mounted && actor == sync.user?.id && epoch == sync.sessionEpoch) {
        setState(() {
          report = data;
          reportActor = actor;
          reportEpoch = epoch;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e.toString();
          report = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() async {
    final d = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: BookingSync.today(),
      initialDateRange: DateTimeRange(start: from, end: to),
    );
    if (d == null || !mounted) return;
    if (d.end.difference(d.start).inDays > 92) {
      setState(() => error = 'Chọn tối đa 93 ngày.');
      return;
    }
    setState(() {
      from = d.start;
      to = d.end;
      report = null;
    });
    await load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final sync = widget.session.bookingSync!;
      if (sync.user?.can('reports') != true) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Báo cáo thu chi'),
            backgroundColor: AppColors.green,
            foregroundColor: Colors.white,
          ),
          body: const Center(
            child: Text('Bạn chưa được cấp quyền xem báo cáo.'),
          ),
        );
      }
      final visibleReport =
          reportActor == sync.user?.id && reportEpoch == sync.sessionEpoch
          ? report
          : null;
      final choices = sync.user!.owner
          ? sync.managedVenues
          : sync.venues
                .where((v) => sync.user!.venueIds.contains(v.id))
                .toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('Báo cáo thu chi'),
          toolbarHeight: 96,
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
        ),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const Text(
                'Tính theo thời điểm thực thu, thực hoàn · Giờ Việt Nam',
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : pick,
                icon: const Icon(Icons.date_range),
                label: Text('${bookingDate(from)} – ${bookingDate(to)}'),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(
                  '${sync.user!.id}:${choices.map((v) => v.id).join(',')}:$venue',
                ),
                initialValue: choices.any((v) => v.id == venue) ? venue : '',
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Tất cả cơ sở được cấp quyền'),
                  ),
                  for (final v in choices)
                    DropdownMenuItem(
                      value: v.id,
                      child: Text(v.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) {
                        setState(() {
                          venue = v == '' ? null : v;
                          report = null;
                        });
                        load();
                      },
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (visibleReport != null) ...[
                if (visibleReport['activity'] is List) ...[
                  const Text(
                    'Hoạt động theo ngày sử dụng · Trạng thái hiện tại',
                  ),
                  for (final row
                      in (visibleReport['activity'] as List).cast<Map>())
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          '${row['source'] == 'social'
                              ? 'Vé social'
                              : row['source'] == 'tournament'
                              ? 'Giải đấu'
                              : 'Đặt sân theo giờ'}: ${row['orders']} đơn · ${row['cancelled']} đã hủy · ${row['attended']} đã điểm danh',
                        ),
                      ),
                    ),
                ],
                for (final field in const {
                  'collected': 'Đã thu trong kỳ',
                  'refunded': 'Đã hoàn trong kỳ',
                  'net': 'Thu ròng trong kỳ',
                  'pendingRefund': 'Chờ hoàn · Tất cả thời điểm',
                }.entries)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(field.value),
                          Text(
                            bookingMoney(
                              (visibleReport[field.key] as num).toInt(),
                            ),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                const Text(
                  'Khoản chờ hoàn chưa bị trừ khỏi thu ròng. Báo cáo gồm đặt sân, vé social và giải đấu trên máy chủ.',
                ),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: visibleReport['csv'] as String),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Đã sao chép CSV. Có thể dán vào tệp để mở trong Excel.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.copy),
                  label: const Text('Sao chép báo cáo CSV'),
                ),
                if ((visibleReport['rows'] as List).isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Không có giao dịch trong khoảng đã chọn.'),
                  ),
                for (final row
                    in (visibleReport['rows'] as List)
                        .cast<Map<String, dynamic>>())
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${row['kind'] == 'receipt' ? (row['source'] == 'social'
                                      ? 'Thu tiền vé social'
                                      : row['source'] == 'tournament'
                                      ? 'Phí giải đấu'
                                      : 'Thu tại sân') : 'Hoàn tiền'} · ${bookingMoney((row['amount'] as num).toInt())}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text('${row['venueName']} · ${row['courtName']}'),
                          Text(
                            '${row['contactName']} · Người ghi nhận: ${row['actorName']}',
                          ),
                          Text(_time(row['at'] as String)),
                          Text('Mã đơn: ${row['bookingId']}'),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    },
  );
  String _time(String value) {
    final d = DateTime.parse(value).toUtc().add(const Duration(hours: 7));
    return '${bookingDate(d)} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}
