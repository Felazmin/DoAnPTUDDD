import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'booking_sync.dart';
import 'realtime_sync.dart';
import 'online_api.dart';
import 'communication_views.dart' show communicationDate;

String reportSource(String source) => switch (source) {
  'social' => 'Vé social',
  'tournament' => 'Giải đấu',
  _ => 'Đặt sân theo giờ',
};

class ServerSystemReportScreen extends StatefulWidget {
  const ServerSystemReportScreen({
    super.key,
    required this.session,
    this.initialRange,
    this.dashboard = false,
    this.onTab,
  });
  final DemoSession session;
  final DateTimeRange? initialRange;
  final bool dashboard;
  final ValueChanged<int>? onTab;
  @override
  State<ServerSystemReportScreen> createState() => _ServerSystemReportState();
}

class _ServerSystemReportState extends State<ServerSystemReportScreen> {
  late final sync = widget.session.bookingSync!;
  late final actor = sync.user?.id, epoch = sync.sessionEpoch;
  late DateTime from =
      widget.initialRange?.start ??
      BookingSync.today().subtract(const Duration(days: 6));
  late DateTime to = widget.initialRange?.end ?? BookingSync.today();
  Map<String, dynamic>? report;
  String? error, sport;
  bool busy = false, exporting = false;
  int _request = 0;
  Timer? _fallback;
  LiveRefreshBinding? _live;
  bool get allowed =>
      mounted &&
      actor != null &&
      sync.user?.id == actor &&
      sync.sessionEpoch == epoch &&
      sync.user?.role == 'admin';
  bool get current => allowed && ModalRoute.of(context)?.isCurrent == true;
  @override
  void initState() {
    super.initState();
    sync.addListener(accountChanged);
    _live = LiveRefreshBinding(
      sync.realtime,
      active: () => current,
      refresh: load,
      isBusy: () => busy || exporting,
      scopes: const {'reports', 'venues', 'engagement'},
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (allowed) unawaited(load());
    });
    _fallback = Timer.periodic(const Duration(seconds: 8), (_) {
      if (current && _live!.allowSafetyPoll) unawaited(load());
    });
  }

  void accountChanged() {
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    if (!allowed || busy || exporting) return;
    final request = ++_request, first = from, last = to, selectedSport = sport;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = await sync.api.systemReport(
        first,
        last,
        sport: selectedSport,
      );
      if (allowed && request == _request) setState(() => report = next);
    } catch (e) {
      if (allowed && request == _request) {
        if (e is OnlineFailure && e.status == 401) sync.clear();
        if (mounted) {
          setState(() {
            error = '$e';
            report = null;
          });
        }
      }
    } finally {
      if (mounted && request == _request) setState(() => busy = false);
    }
  }

  Future<void> period(int days) async {
    setState(() {
      to = BookingSync.today();
      from = to.subtract(Duration(days: days - 1));
      report = null;
    });
    await load();
  }

  Future<void> pick() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: BookingSync.today(),
      initialDateRange: DateTimeRange(start: from, end: to),
    );
    if (!allowed || range == null) return;
    if (range.duration.inDays > 92) {
      setState(() => error = 'Chọn tối đa 93 ngày.');
      return;
    }
    setState(() {
      from = range.start;
      to = range.end;
      report = null;
    });
    await load();
  }

  Future<void> export(bool pdf) async {
    if (!allowed || report == null || busy || exporting) return;
    final snapshot = report!;
    setState(() => exporting = true);
    try {
      final bytes = pdf
          ? await reportPdf(snapshot)
          : Uint8List.fromList(
              const Utf8Encoder().convert('\uFEFF${snapshot['csv']}'),
            );
      if (!mounted || !allowed) return;
      final name =
          'SportMatch-${snapshot['from']}-${snapshot['to']}.${pdf ? 'pdf' : 'csv'}';
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          title: 'Báo cáo SportMatch',
          files: [
            XFile.fromData(
              bytes,
              mimeType: pdf ? 'application/pdf' : 'text/csv',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (allowed) {
        setState(() => error = 'Không thể xuất báo cáo. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  void dispose() {
    _fallback?.cancel();
    _live?.dispose();
    sync.removeListener(accountChanged);
    super.dispose();
  }

  Widget card(String title, String value) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 22,
              color: AppColors.green,
            ),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (!allowed) {
      return Scaffold(
        appBar: AppBar(title: const Text('Báo cáo hệ thống')),
        body: const Center(child: Text('Chỉ Admin được xem dữ liệu hệ thống.')),
      );
    }
    final data = report, system = data?['system'] as Map?;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.dashboard ? 'Tổng quan hệ thống' : 'Báo cáo hệ thống',
          style: const TextStyle(fontSize: 18),
          maxLines: 2,
        ),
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
            ListenableBuilder(
              listenable: sync.realtime,
              builder: (_, _) => Text(
                sync.realtime.connected
                    ? 'Đang cập nhật trực tiếp'
                    : 'Kết nối trực tiếp gián đoạn · Đang thử lại',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final days in [1, 7, 30])
                  OutlinedButton(
                    onPressed: busy || exporting ? null : () => period(days),
                    child: Text(days == 1 ? 'Hôm nay' : '$days ngày'),
                  ),
                OutlinedButton(
                  onPressed: busy || exporting ? null : pick,
                  child: const Text('Chọn ngày'),
                ),
              ],
            ),
            Text('${bookingDate(from)} – ${bookingDate(to)}'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: sport ?? '',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Môn thể thao của cơ sở',
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('Tất cả môn')),
                for (final s in [
                  'Cầu lông',
                  'Pickleball',
                  'Bóng đá',
                  'Bóng rổ',
                  'Quần vợt',
                  'Bóng bàn',
                  'Đa năng',
                ])
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: busy || exporting
                  ? null
                  : (value) {
                      setState(() {
                        sport = value == '' ? null : value;
                        report = null;
                      });
                      unawaited(load());
                    },
            ),
            if (busy || exporting) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (data != null) ...[
              const SizedBox(height: 12),
              const Text('Thu chi theo thời điểm thực thu/hoàn · Giờ Việt Nam'),
              for (final metric in {
                'collected': 'Đã thu trong kỳ',
                'refunded': 'Đã hoàn trong kỳ',
                'net': 'Thu ròng trong kỳ',
                'pendingRefund': 'Chờ hoàn · Tất cả thời điểm',
              }.entries)
                card(
                  metric.value,
                  bookingMoney((data[metric.key] as num).toInt()),
                ),
              const Text(
                'Khoản chờ hoàn chưa bị trừ khỏi thu ròng. Không phải số dư hay đối soát ngân hàng.',
              ),
              card('Tổng đơn theo ngày sử dụng', '${data['totalOrders']}'),
              card(
                'Đơn đã hủy theo ngày sử dụng',
                '${data['cancelledOrders']}',
              ),
              for (final row in (data['bySource'] as List).cast<Map>())
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          reportSource(row['source'] as String),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${row['orders']} đơn · ${row['confirmed']} đã thanh toán còn hiệu lực · ${row['attended']} đã điểm danh',
                        ),
                        Text(
                          'Đã thu: ${bookingMoney((row['collected'] as num).toInt())}',
                        ),
                        Text(
                          'Đã hoàn: ${bookingMoney((row['refunded'] as num).toInt())}',
                        ),
                      ],
                    ),
                  ),
                ),
              if (system != null) ...[
                const SizedBox(height: 16),
                const Text(
                  'Tài khoản toàn hệ thống · Hiện tại',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                card(
                  'Khách hàng / Đang hoạt động',
                  '${system['customers']} / ${system['activeCustomers']}',
                ),
                card(
                  'Chủ sân / Nhân viên',
                  '${system['owners']} / ${system['employees']}',
                ),
                card('Khách đăng ký mới trong kỳ', '${system['newCustomers']}'),
                Text(
                  '${system['undatedCustomers']} khách chưa có ngày đăng ký; không tính vào số mới.',
                ),
                card(
                  'Cơ sở chờ duyệt / Nhóm chờ duyệt',
                  '${system['pendingVenues']} / ${system['pendingGroups']}',
                ),
                card('Yêu cầu hỗ trợ đang mở', '${system['openSupport']}'),
                if (widget.onTab != null)
                  OutlinedButton(
                    onPressed: () => widget.onTab!(2),
                    child: const Text('Mở mục Duyệt'),
                  ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Diễn biến thu–hoàn theo ngày',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final row in (data['daily'] as List).cast<Map>())
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${row['date']} · ${row['orders']} đơn sử dụng'),
                  subtitle: Text(
                    'Thu ${bookingMoney((row['collected'] as num).toInt())}\nHoàn ${bookingMoney((row['refunded'] as num).toInt())}',
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: busy || exporting ? null : () => export(false),
                    child: const Text('Xuất CSV'),
                  ),
                  OutlinedButton(
                    onPressed: busy || exporting ? null : () => export(true),
                    child: const Text('Xuất PDF'),
                  ),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () async {
                            await Clipboard.setData(
                              ClipboardData(text: '${data['csv']}'),
                            );
                          },
                    child: const Text('Sao chép CSV'),
                  ),
                ],
              ),
              Text(
                'Cập nhật: ${communicationDate(data['generatedAt'])}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<Uint8List> reportPdf(Map<String, dynamic> data) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter.ttf'));
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (_) => pw.Text(
        'SportMatch · Báo cáo hệ thống',
        style: pw.TextStyle(fontSize: 18),
      ),
      footer: (c) => pw.Text('Trang ${c.pageNumber}/${c.pagesCount}'),
      build: (_) => [
        pw.Text('${data['from']} – ${data['to']} · Giờ Việt Nam'),
        pw.SizedBox(height: 12),
        for (final metric in {
          'collected': 'Đã thu',
          'refunded': 'Đã hoàn',
          'net': 'Thu ròng',
          'pendingRefund': 'Chờ hoàn (mọi thời điểm)',
        }.entries)
          pw.Text(
            '${metric.value}: ${bookingMoney((data[metric.key] as num).toInt())}',
          ),
        pw.Text(
          'Tổng đơn theo ngày sử dụng: ${data['totalOrders']}; đã hủy: ${data['cancelledOrders']}',
        ),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['Ngày', 'Đơn', 'Đã thu', 'Đã hoàn', 'Thu ròng'],
          cellStyle: pw.TextStyle(fontSize: 9),
          headerStyle: pw.TextStyle(fontSize: 9),
          data: [
            for (final r in (data['daily'] as List).cast<Map>())
              [
                '${r['date']}',
                '${r['orders']}',
                bookingMoney((r['collected'] as num).toInt()),
                bookingMoney((r['refunded'] as num).toInt()),
                bookingMoney((r['net'] as num).toInt()),
              ],
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          'Nguồn: SQL Server. Không phải sao kê hay đối soát ngân hàng. Chờ hoàn chưa trừ khỏi thu ròng.',
        ),
      ],
    ),
  );
  return document.save();
}
