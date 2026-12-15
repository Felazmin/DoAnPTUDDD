import 'online_api.dart';
import 'voucher_views.dart';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../screens/admin_dashboard_screen.dart' show AdminTransactionChart;
import '../screens/admin_management_screen.dart';
import '../screens/admin_system_report_screen.dart';
import '../screens/approval_center_screen.dart';
import '../widgets/design.dart';
import 'api_snapshot.dart';
import 'booking_sync.dart';
import 'communication_views.dart';
import 'engagement_views.dart';

class ClassicAdminDashboard extends StatefulWidget {
  const ClassicAdminDashboard({super.key, required this.session, this.onTab});
  final DemoSession session;
  final ValueChanged<int>? onTab;
  @override
  State<ClassicAdminDashboard> createState() => _ClassicAdminDashboardState();
}

class _ClassicAdminDashboardState extends State<ClassicAdminDashboard> {
  int period = 1;
  DateTimeRange? custom;
  DateTimeRange get range {
    if (custom != null) return custom!;
    final day = BookingSync.today();
    if (period == 0) return DateTimeRange(start: day, end: day);
    if (period == 2) {
      return DateTimeRange(start: DateTime(day.year, day.month), end: day);
    }
    final monday = day.subtract(Duration(days: day.weekday - 1));
    return DateTimeRange(
      start: monday.subtract(const Duration(days: 7)),
      end: monday.subtract(const Duration(days: 1)),
    );
  }

  void open(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  void review() => widget.onTab != null
      ? widget.onTab!(2)
      : open(ApprovalCenterScreen(session: widget.session));
  Future<void> pick() async {
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: BookingSync.today(),
      initialDateRange: range,
    );
    if (!mounted || selected == null) return;
    if (selected.duration.inDays > 92) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Chọn tối đa 93 ngày.')));
      return;
    }
    setState(() => custom = selected);
  }

  Widget card(List<Widget> children, {Key? key}) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget heading(String text, String link, VoidCallback action) => Row(
    children: [
      Expanded(
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      TextButton(onPressed: action, child: Text(link)),
    ],
  );
  Widget metric(String id, String title, String value, String note) =>
      Container(
        key: Key('admin-metric-$id'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            Text(
              note,
              style: const TextStyle(fontSize: 10, color: AppColors.muted),
            ),
          ],
        ),
      );
  @override
  Widget build(BuildContext context) {
    final s = widget.session, r = range;
    return ApiSnapshot(
      session: s,
      role: 'admin',
      identity: '${r.start}/${r.end}',
      load: () => s.bookingSync!.api.systemReport(r.start, r.end),
      builder: (context, data, busy, error, reload) {
        final system = data?['system'] as Map?;
        String number(dynamic value) =>
            data == null || value == null ? '—' : '$value';
        final pending = data == null
            ? null
            : ((system?['pendingVenues'] as num?)?.toInt() ?? 0) +
                  ((system?['pendingGroups'] as num?)?.toInt() ?? 0);
        final metrics = [
          metric(
            'users',
            'Người dùng',
            number(system?['customers']),
            system == null
                ? 'Đang tải dữ liệu'
                : '${(system['customers'] as num) - (system['activeCustomers'] as num)} tài khoản đã khóa',
          ),
          metric(
            'owners',
            'Chủ sân',
            number(system?['owners']),
            'Tài khoản quản lý cơ sở',
          ),
          metric(
            'facilities',
            'Cơ sở',
            number(data?['venueCount']),
            '${number(system?['publishedVenues'])} đang công khai',
          ),
          metric(
            'bookings',
            'Lượt sử dụng',
            number(data?['totalOrders']),
            'Đặt sân, social và giải đấu',
          ),
          metric(
            'received',
            'Giá trị giao dịch',
            data == null
                ? '—'
                : bookingMoney((data['collected'] as num).toInt()),
            'Theo ngày thu · Trước hoàn tiền',
          ),
          metric('fees', 'Phí nền tảng', '—', 'Chưa có phí thực thu'),
        ];
        final daily = <DateTime, int>{
          for (final d in (data?['daily'] as List? ?? []))
            DateTime.parse(d['date'] as String): (d['collected'] as num)
                .toInt(),
        };
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.green,
            foregroundColor: Colors.white,
            centerTitle: true,
            toolbarHeight: MediaQuery.textScalerOf(context).scale(1) > 1.4
                ? 104
                : 64,
            title: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Dashboard',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  'Quản trị viên · Tổng quan hệ thống',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10),
                ),
              ],
            ),
            actions: [CommunicationShortcuts(session: s)],
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              key: const PageStorageKey('admin-dashboard-api'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                snapshotStatus(busy, error, reload),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < 3; i++)
                      ChoiceChip(
                        key: Key('admin-period-$i'),
                        label: Text(['Hôm nay', 'Tuần trước', 'Tháng này'][i]),
                        selected: custom == null && period == i,
                        onSelected: busy
                            ? null
                            : (_) => setState(() {
                                period = i;
                                custom = null;
                              }),
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${bookingDate(r.start)} – ${bookingDate(r.end)}',
                        key: const Key('admin-dashboard-range'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      key: const Key('admin-custom-period'),
                      onPressed: busy ? null : pick,
                      child: const Text('Chọn kỳ'),
                    ),
                  ],
                ),
                const Text(
                  'Tài khoản và cơ sở: hiện tại · Lượt sử dụng và tiền: theo kỳ',
                  style: TextStyle(fontSize: 10, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < metrics.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: metrics[i]),
                          const SizedBox(width: 8),
                          Expanded(child: metrics[i + 1]),
                        ],
                      ),
                    ),
                  ),
                card([
                  heading(
                    'Xu hướng giao dịch',
                    'Xem báo cáo',
                    () => open(
                      AdminSystemReportScreen(session: s, initialRange: r),
                    ),
                  ),
                  const Text(
                    'Triệu đồng',
                    style: TextStyle(fontSize: 10, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (data != null)
                    AdminTransactionChart(values: daily)
                  else
                    const SizedBox(
                      height: 120,
                      child: Center(child: Text('Chưa có dữ liệu báo cáo')),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    data == null
                        ? 'Chưa tải được tổng thu'
                        : 'Tổng ${bookingMoney((data['collected'] as num).toInt())}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ]),
                card([
                  heading('Yêu cầu chờ duyệt', 'Trung tâm duyệt', review),
                  Text(
                    number(pending),
                    key: const Key('admin-dashboard-pending'),
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      color: AppColors.darkGreen,
                    ),
                  ),
                  Text(
                    'Cơ sở / sửa hồ sơ: ${number(system?['pendingVenues'])}',
                  ),
                  const SizedBox(height: 8),
                  Text('Hội nhóm: ${number(system?['pendingGroups'])}'),
                  const SizedBox(height: 8),
                  const Text(
                    'Số lượng theo các nhóm duyệt hiện có trên hệ thống.',
                    style: TextStyle(fontSize: 10, color: AppColors.muted),
                  ),
                ]),
                card([
                  const Text(
                    'Ưu tiên xử lý hôm nay',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${number(system?['openSupport'])} yêu cầu hỗ trợ chưa đóng',
                  ),
                  Text(
                    'Hoàn tiền chờ xử lý: ${data == null ? '—' : bookingMoney((data['pendingRefund'] as num).toInt())}',
                  ),
                ]),
                OutlinedButton.icon(
                  key: const Key('admin-vouchers'),
                  onPressed: () =>
                      open(ServerVoucherWallet(session: s, manage: true)),
                  icon: const Icon(Icons.local_offer_outlined),
                  label: const Text('Quản lý ưu đãi'),
                ),
                const Text(
                  'Các phân hệ quản trị',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, c) {
                    final count =
                        MediaQuery.textScalerOf(context).scale(12) > 17 ? 2 : 3;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in [
                          (0, 'Sân & cơ sở', Icons.location_on_outlined),
                          (1, 'Chủ sân', Icons.person_outline),
                          (2, 'Người dùng', Icons.people_outline),
                          (3, 'Đánh giá', Icons.star_outline),
                          (7, 'Hỗ trợ', Icons.support_agent),
                          (6, 'Hội nhóm', Icons.groups_outlined),
                        ])
                          SizedBox(
                            width: (c.maxWidth - 8 * (count - 1)) / count,
                            child: card([
                              Icon(item.$3, color: AppColors.green),
                              TextButton(
                                key: Key('admin-module-${item.$1}'),
                                onPressed: () => open(
                                  AdminManagementScreen(
                                    session: s,
                                    initialKind: item.$1,
                                  ),
                                ),
                                child: Text(
                                  item.$2,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ]),
                          ),
                      ],
                    );
                  },
                ),
                card([
                  heading(
                    'Hỗ trợ và phản hồi',
                    'Danh sách',
                    () => open(
                      ServerEngagementScreen(
                        session: s,
                        resource: 'tickets',
                        admin: true,
                      ),
                    ),
                  ),
                  const Text(
                    'Theo dõi yêu cầu hỗ trợ và phản hồi của người dùng.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }
}
