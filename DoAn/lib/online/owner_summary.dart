import 'synced_booking_views.dart';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import 'api_snapshot.dart';
import 'booking_sync.dart';
import 'online_api.dart';
import 'staff_views.dart';
import 'venue_management_views.dart';

Widget _tile(
  String id,
  IconData icon,
  String value,
  String label,
  VoidCallback? open,
) => Card(
  elevation: 0,
  color: Colors.white,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(8),
    side: const BorderSide(color: AppColors.border),
  ),
  child: InkWell(
    key: Key(id),
    onTap: open,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.green, size: 22),
          const SizedBox(height: 8),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ],
      ),
    ),
  ),
);

class ServerOwnerProfileSummary extends StatelessWidget {
  const ServerOwnerProfileSummary({super.key, required this.session});
  final DemoSession session;
  @override
  Widget build(BuildContext context) => ApiSnapshot(
    session: session,
    role: 'owner',
    scopes: const {'staff', 'venues', 'catalog'},
    load: () async {
      final venues = await session.bookingSync!.api.ownerVenues();
      final staff = await session.bookingSync!.api.staff();
      return {'venues': venues, 'staff': staff};
    },
    builder: (context, data, busy, error, reload) {
      final venues = (data?['venues'] as List?)?.cast<OnlineVenue>();
      final staff = (data?['staff'] as List?)?.cast<Map<String, dynamic>>();
      void open(Widget child) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => child),
      );
      return Column(
        children: [
          snapshotStatus(busy, error, reload),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _tile(
                  'owner-api-venues',
                  Icons.location_on_outlined,
                  venues == null ? '—' : '${venues.length} cơ sở',
                  'Sân của tôi',
                  () => open(ServerVenueDirectory(session: session)),
                ),
              ),
              Expanded(
                child: _tile(
                  'owner-api-employees',
                  Icons.people_outline,
                  staff == null
                      ? '—'
                      : '${staff.where((s) => s['active'] == true).length} người',
                  'Nhân viên hoạt động',
                  () => open(ServerStaffDirectory(session: session)),
                ),
              ),
              Expanded(
                child: _tile(
                  'owner-api-pending',
                  Icons.fact_check_outlined,
                  venues == null
                      ? '—'
                      : '${venues.where((v) => v.reviewState == 'pending').length} hồ sơ',
                  'Cơ sở chờ duyệt',
                  () => open(ServerVenueDirectory(session: session)),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class ServerOwnerDashboardSummary extends StatelessWidget {
  const ServerOwnerDashboardSummary({
    super.key,
    required this.session,
    required this.selected,
  });
  final DemoSession session;
  final String selected;
  @override
  Widget build(BuildContext context) => ApiSnapshot(
    session: session,
    role: 'owner',
    identity: selected,
    scopes: const {'staff', 'venues', 'catalog', 'bookings', 'reports'},
    load: () async {
      final sync = session.bookingSync!, today = BookingSync.today();
      await sync.refresh(today);
      if (sync.error != null) throw OnlineFailure(sync.error!);
      final revenue = sync.managedVenues.isEmpty
          ? <String, dynamic>{
              'net': 0,
              'bySource': [
                {
                  'source': 'booking',
                  'orders': 0,
                  'cancelled': 0,
                  'confirmed': 0,
                  'units': 0,
                },
              ],
            }
          : await sync.api.systemReport(
              today,
              today,
              venue: selected == '*' ? null : sync.serverVenueId(selected),
            );
      return {
        'venues': List<OnlineVenue>.of(sync.managedVenues),
        'bookings': List<OnlineBooking>.of(sync.bookings),
        'revenue': revenue,
        'day': today,
      };
    },
    builder: (context, data, busy, error, reload) {
      final venueId = session.bookingSync!.serverVenueId(selected);
      final venues = (data?['venues'] as List? ?? [])
          .cast<OnlineVenue>()
          .where((v) => selected == '*' || v.id == venueId)
          .toList();
      final active = venues
          .where((v) => v.active && v.hasPublished && !v.adminSuspended)
          .expand((v) => v.courts.where((c) => c.active))
          .toList();
      final capacity = venues
          .where((v) => v.active && v.hasPublished && !v.adminSuspended)
          .fold<int>(
            0,
            (n, v) =>
                n +
                v.courts.where((c) => c.active).length *
                    (v.closeHour - v.openHour),
          );
      final revenue = data?['revenue'] as Map?;
      final facts = (revenue?['bySource'] as List? ?? [])
          .cast<Map>()
          .where((m) => m['source'] == 'booking')
          .firstOrNull;
      final orders =
          ((facts?['orders'] as num?)?.toInt() ?? 0) -
          ((facts?['cancelled'] as num?)?.toInt() ?? 0);
      final unpaid = orders - ((facts?['confirmed'] as num?)?.toInt() ?? 0);
      final bookedHours = (facts?['units'] as num?)?.toInt() ?? 0;
      final values = [
        (
          'bookings',
          'Lịch đặt',
          data == null ? '—' : '$orders',
          data == null
              ? 'Theo ngày sử dụng'
              : '$unpaid lịch chưa xác nhận thanh toán',
        ),
        (
          'net',
          'Thu ròng hôm nay',
          data == null ? '—' : bookingMoney((revenue!['net'] as num).toInt()),
          selected == '*' ? 'Toàn bộ cơ sở' : 'Cơ sở đang chọn',
        ),
        (
          'occupancy',
          'Tỷ lệ lấp đầy',
          data == null
              ? '—'
              : '${(capacity == 0 ? 0 : bookedHours * 100 / capacity).toStringAsFixed(0)}%',
          'Trong giờ hoạt động',
        ),
        (
          'courts',
          'Sân hoạt động',
          data == null
              ? '—'
              : '${active.length}/${venues.fold<int>(0, (n, v) => n + v.courts.length)}',
          'Theo trạng thái sân hiện tại',
        ),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          snapshotStatus(busy, error, reload),
          LayoutBuilder(
            builder: (context, c) {
              final width = MediaQuery.textScalerOf(context).scale(12) > 17
                  ? c.maxWidth
                  : (c.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in values)
                    SizedBox(
                      width: width,
                      child: Container(
                        key: Key('owner-api-metric-${v.$1}'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              v.$2,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              v.$3,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: AppColors.darkGreen,
                              ),
                            ),
                            Text(
                              v.$4,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (data != null)
            Material(
              color: const Color(0xFFFFF4DC),
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                key: const Key('owner-api-unpaid'),
                leading: const Icon(
                  Icons.schedule_outlined,
                  color: Color(0xFFAD7915),
                ),
                title: Text(
                  '$unpaid lịch chưa xác nhận thanh toán',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Kiểm tra chuyển khoản hoặc ghi nhận tiền khách đã trả tại sân.',
                  style: TextStyle(fontSize: 10),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        SyncedBookingsView(session: session, owner: true),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
