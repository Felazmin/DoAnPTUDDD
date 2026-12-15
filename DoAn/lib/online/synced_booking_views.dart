import 'booking_presentation.dart';
import 'realtime_sync.dart';
import '../screens/customer_social_screen.dart';

import 'booking_payment_views.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/demo_session.dart';
import '../booking/demo_booking.dart';
import '../widgets/design.dart';
import '../screens/auth_screen.dart';
import '../screens/management_screen.dart';
import '../screens/customer_account_views.dart';
import 'booking_sync.dart';
import 'online_api.dart';
import 'cancellation_views.dart';

class BookingSyncBoundary extends StatefulWidget {
  const BookingSyncBoundary({
    super.key,
    required this.sync,
    required this.child,
    this.day,
    this.venueId,
  });
  final BookingSync? sync;
  final Widget child;
  final DateTime? day;
  final String? venueId;
  @override
  State<BookingSyncBoundary> createState() => _BookingSyncBoundaryState();
}

class _BookingSyncBoundaryState extends State<BookingSyncBoundary>
    with WidgetsBindingObserver {
  LiveRefreshBinding? _live;
  Timer? timer;
  bool active = true;
  @override
  void initState() {
    super.initState();
    if (widget.sync == null) return;
    _live = LiveRefreshBinding(
      widget.sync!.realtime,
      active: () =>
          mounted && active && ModalRoute.of(context)?.isCurrent == true,
      refresh: () => widget.sync!.refresh(widget.day, widget.venueId),
      isBusy: () => widget.sync!.busy,
      scopes: const {'catalog', 'bookings', 'venues', 'social', 'tournaments'},
    );
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.sync?.refresh(widget.day, widget.venueId);
    });
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (_live?.allowSafetyPoll == false) return;
      if (active &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          widget.sync?.busy == false) {
        widget.sync?.refresh(widget.day, widget.venueId);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && ModalRoute.of(context)?.isCurrent == true) {
      widget.sync?.refresh(widget.day, widget.venueId);
    }
  }

  @override
  void didUpdateWidget(BookingSyncBoundary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day != widget.day || oldWidget.venueId != widget.venueId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.sync?.refresh(widget.day, widget.venueId);
      });
    }
  }

  @override
  void dispose() {
    _live?.dispose();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class BookingSyncStatus extends StatelessWidget {
  const BookingSyncStatus({super.key, required this.sync});
  final BookingSync sync;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (sync.busy) const LinearProgressIndicator(),
      if (sync.error != null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            sync.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: sync.busy ? null : () => sync.refresh(),
          icon: const Icon(Icons.refresh),
          label: const Text('Cập nhật lịch'),
        ),
      ),
    ],
  );
}

/// Used by the existing customer history and owner booking routes.
class SyncedBookingsView extends StatefulWidget {
  const SyncedBookingsView({
    super.key,
    required this.session,
    this.owner = false,
    this.calendar = false,
  });
  final DemoSession session;
  final bool owner, calendar;
  @override
  State<SyncedBookingsView> createState() => _SyncedBookingsViewState();
}

class _SyncedBookingsViewState extends State<SyncedBookingsView> {
  String query = '', status = 'all';
  String? sport;
  DateTime? day;
  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    return BookingSyncBoundary(
      sync: sync,
      child: AnimatedBuilder(
        animation: widget.session,
        builder: (context, _) {
          final permitted =
              sync.user != null &&
              sync.user!.owner == widget.owner &&
              widget.session.user != null &&
              (widget.session.role == DemoRole.owner) == widget.owner;
          final rows = sync.bookings
              .where(
                (b) =>
                    (day == null ||
                        BookingSync.date(b.date) == BookingSync.date(day!)) &&
                    (sport == null || b.sport == sport) &&
                    (status == 'all' ||
                        status == 'cancelled' && b.cancelled ||
                        status == 'upcoming' &&
                            !b.cancelled &&
                            b.endUtc.isAfter(DateTime.now().toUtc()) ||
                        status == 'past' &&
                            !b.cancelled &&
                            !b.endUtc.isAfter(DateTime.now().toUtc())) &&
                    '${b.name} ${b.phone} ${b.id}'.toLowerCase().contains(
                      query.toLowerCase(),
                    ),
              )
              .toList();
          return Scaffold(
            appBar: AppBar(
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              title: Text(
                widget.owner
                    ? widget.calendar
                          ? 'Lịch sân'
                          : 'Chi tiết đặt sân'
                    : 'Lịch đặt sân',
              ),
            ),
            body: !permitted
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Vui lòng đăng nhập để xem lịch đặt trên máy chủ.',
                          ),
                          FilledButton(
                            onPressed: () async {
                              widget.session.logout();
                              await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => widget.owner
                                      ? StaffLoginScreen(
                                          session: widget.session,
                                        )
                                      : AuthScreen(session: widget.session),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                            child: const Text('Đăng nhập'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () => sync.refresh(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        BookingSyncStatus(sync: sync),
                        if (sync.user?.owner == true ||
                            sync.user?.can('schedule') == true)
                          OutlinedButton.icon(
                            key: const Key('manager-tournaments'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ServerTournamentManager(
                                  session: widget.session,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.emoji_events_outlined),
                            label: const Text('Giải đấu, đăng ký & lịch trận'),
                          ),

                        if (sync.user?.owner == true ||
                            sync.user?.employee == true)
                          OutlinedButton.icon(
                            key: const Key('manager-social-orders'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ServerSocialTickets(
                                  session: widget.session,
                                  manage: true,
                                ),
                              ),
                            ),
                            icon: const Icon(
                              Icons.confirmation_number_outlined,
                            ),
                            label: const Text('Vé social, chứng từ & check-in'),
                          ),
                        const Text(
                          'Lịch đặt tại các cơ sở',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const Text(
                          'Theo dõi lịch và trạng thái thanh toán của bạn',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        if (!widget.owner &&
                            widget.session.bookings.any(
                              (b) => b.facilityId.isNotEmpty,
                            ))
                          TextButton(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => CustomerBookingsScreen(
                                  session: widget.session,
                                  localOnly: true,
                                ),
                              ),
                            ),
                            child: const Text('Lịch cơ sở khác · lưu cục bộ'),
                          ),
                        if (widget.owner)
                          TextField(
                            key: const Key('owner-booking-search'),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Tên, số điện thoại hoặc mã lịch',
                            ),
                            onChanged: (v) => setState(() => query = v),
                          ),
                        if (!widget.owner) ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final entry in const {
                                  'all': 'Mọi trạng thái',
                                  'upcoming': 'Sắp tới',
                                  'past': 'Đã qua',
                                  'cancelled': 'Đã hủy',
                                }.entries)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      key: Key('server-history-${entry.key}'),
                                      label: Text(entry.value),
                                      selected: status == entry.key,
                                      onSelected: (_) =>
                                          setState(() => status = entry.key),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${rows.length} lịch trong danh sách',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              PopupMenuButton<String>(
                                key: const Key('server-history-sport'),
                                tooltip: 'Lọc môn thể thao',
                                onSelected: (v) => setState(
                                  () => sport = v.isEmpty ? null : v,
                                ),
                                itemBuilder: (_) => [
                                  for (final v in {
                                    '',
                                    ...sync.bookings.map((b) => b.sport),
                                  })
                                    PopupMenuItem(
                                      value: v,
                                      child: Text(v.isEmpty ? 'Tất cả môn' : v),
                                    ),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    sport ?? 'Lọc môn thể thao',
                                    style: const TextStyle(
                                      color: AppColors.green,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Text(
                            'Hiển thị tối đa 100 lịch gần nhất của tài khoản.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: day == null,
                                onSelected: (_) => setState(() => day = null),
                              ),
                              for (var i = 0; i < 7; i++)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: ChoiceChip(
                                    label: Text(
                                      bookingDate(
                                        BookingSync.today().add(
                                          Duration(days: i),
                                        ),
                                      ),
                                    ),
                                    selected:
                                        day ==
                                        BookingSync.today().add(
                                          Duration(days: i),
                                        ),
                                    onSelected: (_) => setState(
                                      () => day = BookingSync.today().add(
                                        Duration(days: i),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (rows.isEmpty && !sync.busy)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Không có lịch đặt phù hợp.'),
                          ),
                        for (final b in rows)
                          ServerBookingCard(
                            booking: b,
                            manager: widget.owner,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => SyncedBookingDetail(
                                  session: widget.session,
                                  id: b.id,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }
}

class SyncedBookingDetail extends StatefulWidget {
  const SyncedBookingDetail({
    super.key,
    required this.session,
    required this.id,
  });
  final DemoSession session;
  final String id;
  @override
  State<SyncedBookingDetail> createState() => _SyncedBookingDetailState();
}

class _SyncedBookingDetailState extends State<SyncedBookingDetail> {
  bool busy = false;
  String? error;
  Future<void> cancellation(OnlineBooking b, String action) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ServerCancellationForm(
          session: widget.session,
          booking: b,
          action: action,
        ),
      ),
    );
    if (mounted) await widget.session.bookingSync!.refresh();
  }

  Future<void> attendance(OnlineBooking b, String state) async {
    final sync = widget.session.bookingSync!;
    final actor = sync.user?.id;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận điểm danh?'),
        content: Text('${b.name} · ${b.courtName}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || actor != sync.user?.id) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.cancellationAction(b.id, 'attendance', {
        'revision': b.revision,
        'state': state,
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> receipt(OnlineBooking b) async {
    final sync = widget.session.bookingSync!;
    final actor = sync.user?.id;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận đã thu tiền?'),
        content: Text('Bạn đã nhận ${bookingMoney(b.total)} từ ${b.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đã nhận tiền'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || actor != sync.user?.id) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sync.receipt(b);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is OnlineFailure ? e.message : 'Chưa xác nhận được kết quả thu tiền. Hãy cập nhật lịch trước khi thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.session.bookingSync!;
    return BookingSyncBoundary(
      sync: sync,
      child: AnimatedBuilder(
        animation: widget.session,
        builder: (context, _) {
          final b = sync.user == null
              ? null
              : sync.bookings.where((b) => b.id == widget.id).firstOrNull;
          return Scaffold(
            appBar: AppBar(
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              title: const Text('Chi tiết đặt sân'),
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                BookingSyncStatus(sync: sync),
                if (b == null)
                  const Text(
                    'Không có lịch đặt hoặc phiên đăng nhập đã hết hạn.',
                  )
                else ...[
                  ...serverBookingSections(b),
                  if (b.transfer)
                    BookingPaymentPanel(
                      key: ValueKey(
                        'booking-payment-panel-${sync.sessionEpoch}-${b.id}',
                      ),
                      session: widget.session,
                      booking: b,
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (!b.transfer &&
                      sync.user!.can('onsite', b.venueId) &&
                      !b.paid &&
                      !b.cancelled &&
                      b.cancellationStatus != 'requested' &&
                      b.endUtc.isAfter(DateTime.now().toUtc()))
                    FilledButton.icon(
                      key: const Key('booking-payment'),
                      onPressed: busy || sync.busy ? null : () => receipt(b),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        busy ? 'Đang ghi nhận…' : 'Ghi nhận thu tại sân',
                      ),
                    ),
                  if (sync.user!.can('attendance', b.venueId) &&
                      !b.cancelled &&
                      b.cancellationStatus != 'requested')
                    for (final action in <String, String>{
                      if (b.attendance == 'pending' &&
                          b.paid &&
                          DateTime.now().toUtc().isAfter(
                            b.startUtc.subtract(const Duration(minutes: 30)),
                          ) &&
                          DateTime.now().toUtc().isBefore(b.endUtc))
                        'checked_in': 'Xác nhận nhận sân',
                      if (b.attendance == 'checked_in' &&
                          !DateTime.now().toUtc().isBefore(b.endUtc))
                        'completed': 'Hoàn tất buổi chơi',
                      if (b.attendance == 'pending' &&
                          !DateTime.now().toUtc().isBefore(b.endUtc))
                        'absent': 'Ghi nhận vắng mặt',
                    }.entries)
                      FilledButton(
                        key: Key('api-attendance-${action.key}'),
                        onPressed: busy || sync.busy
                            ? null
                            : () => attendance(b, action.key),
                        child: Text(action.value),
                      ),
                  if (sync.user!.role == 'customer' && b.canRequestCancellation)
                    FilledButton.icon(
                      key: const Key('api-request-cancellation'),
                      onPressed: busy || sync.busy
                          ? null
                          : () => cancellation(b, 'request'),
                      icon: const Icon(Icons.cancel_outlined),
                      label: Text(
                        b.cancellationStatus == 'rejected'
                            ? 'Gửi lại yêu cầu hủy'
                            : 'Yêu cầu hủy lịch',
                      ),
                    ),
                  if (sync.user!.owner &&
                      b.cancellationStatus == 'requested') ...[
                    FilledButton(
                      key: const Key('api-approve-cancellation'),
                      onPressed: busy || sync.busy
                          ? null
                          : () => cancellation(b, 'approve'),
                      child: const Text('Duyệt hủy và trả chỗ'),
                    ),
                    OutlinedButton(
                      key: const Key('api-reject-cancellation'),
                      onPressed: busy || sync.busy
                          ? null
                          : () => cancellation(b, 'reject'),
                      child: const Text('Từ chối yêu cầu hủy'),
                    ),
                  ],
                  if (sync.user!.can('refund', b.venueId) &&
                      b.refundStatus == 'pending')
                    FilledButton.icon(
                      key: const Key('api-record-refund'),
                      onPressed: busy || sync.busy
                          ? null
                          : () => cancellation(b, 'refund'),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        'Ghi nhận đã hoàn ${bookingMoney(b.refundAmount)}',
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
