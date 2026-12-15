import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'online_api.dart';

String onlineDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime onlineToday() {
  final d = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime(d.year, d.month, d.day);
}

String onlineMoney(int n) =>
    '${n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')} đ';

class OnlineBookingScreen extends StatefulWidget {
  const OnlineBookingScreen({super.key, this.api});
  final OnlineApi? api;
  @override
  State<OnlineBookingScreen> createState() => _OnlineBookingScreenState();
}

class _OnlineBookingScreenState extends State<OnlineBookingScreen>
    with WidgetsBindingObserver {
  late final OnlineApi api;
  final identifier = TextEditingController();
  final password = TextEditingController();
  OnlineUser? user;
  List<OnlineVenue> venues = [];
  List<OnlineCourt> courts = [];
  List<OnlineBooking> bookings = [];
  String? venueId, error;
  DateTime day = onlineToday();
  DateTime? updated;
  bool busy = false, paused = false, childOpen = false;
  int generation = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    api =
        widget.api ??
        OnlineApi(baseUrl: onlineBaseUrl, allowInsecureHttp: kDebugMode);
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!paused && !childOpen && ModalRoute.of(context)?.isCurrent == true) {
        refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    paused = state != AppLifecycleState.resumed;
    if (!paused && !childOpen) refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    api.close();
    identifier.dispose();
    password.dispose();
    super.dispose();
  }

  void signOut() {
    generation++;
    api.logout();
    setState(() {
      user = null;
      courts = [];
      venues = [];
      bookings = [];
      venueId = null;
      updated = null;
      busy = false;
    });
  }

  void failure(Object e) {
    if (e is OnlineFailure && e.status == 401) signOut();
    setState(
      () => error = e is OnlineFailure
          ? e.message
          : 'Không đọc được dữ liệu. Vui lòng thử lại.',
    );
  }

  Future<void> login() async {
    if (identifier.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Vui lòng nhập tài khoản và mật khẩu.');
      return;
    }
    final version = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.login(identifier.text, password.text);
      if (!mounted || version != generation) return;
      if (!['customer', 'owner'].contains(result.role)) {
        api.logout();
        throw const OnlineFailure('API hiện hỗ trợ khách hàng và chủ sân.');
      }
      setState(() {
        user = result;
        busy = false;
        password.clear();
      });
      await refresh();
    } catch (e) {
      if (mounted && version == generation) {
        failure(e);
        setState(() => busy = false);
      }
    }
  }

  Future<void> refresh() async {
    if (busy || user == null || childOpen || paused) return;
    final version = generation;
    setState(() => busy = true);
    try {
      final nextVenues = await api.venues();
      final selected =
          venueId ?? (nextVenues.isEmpty ? null : nextVenues.first.id);
      final nextBookings = await api.bookings();
      final nextCourts = selected == null || user!.owner
          ? <OnlineCourt>[]
          : await api.availability(selected, onlineDate(day));
      if (!mounted || version != generation) return;
      setState(() {
        venues = nextVenues;
        venueId = selected;
        bookings = nextBookings;
        courts = nextCourts;
        updated = DateTime.now();
        error = null;
      });
    } catch (e) {
      if (mounted && version == generation) failure(e);
    } finally {
      if (mounted && version == generation) setState(() => busy = false);
    }
  }

  Future<void> pickDay() async {
    childOpen = true;
    final today = onlineToday();
    final selected = await showDatePicker(
      context: context,
      initialDate: day.isBefore(today) ? today : day,
      firstDate: today,
      lastDate: today.add(const Duration(days: 30)),
    );
    childOpen = false;
    if (!mounted) return;
    if (selected != null) {
      setState(() {
        day = selected;
        courts = [];
      });
    }
    await refresh();
  }

  Future<void> book(OnlineCourt court) async {
    childOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _BookingForm(api: api, court: court, day: day, user: user!),
      ),
    );
    childOpen = false;
    if (mounted) await refresh();
  }

  Future<void> receipt(OnlineBooking booking) async {
    childOpen = true;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận đã thu tiền?'),
        content: Text(
          'Chỉ xác nhận sau khi đã nhận ${onlineMoney(booking.total)} từ ${booking.name}.',
        ),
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
    if (!mounted) return;
    Object? receiptError;
    if (yes == true) {
      setState(() => busy = true);
      try {
        await api.recordReceipt(booking);
      } catch (e) {
        receiptError = e;
      }
      if (!mounted) return;
      setState(() => busy = false);
    }
    childOpen = false;
    if (yes == true) await refresh();
    if (mounted && receiptError != null) failure(receiptError);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đặt sân trực tuyến'),
        actions: [
          if (user != null)
            IconButton(
              tooltip: 'Tải lại',
              onPressed: busy || childOpen ? null : refresh,
              icon: const Icon(Icons.refresh),
            ),
          if (user != null)
            IconButton(
              tooltip: 'Đăng xuất trực tuyến',
              onPressed: busy || childOpen ? null : signOut,
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: user == null
                  ? loginView()
                  : RefreshIndicator(
                      onRefresh: refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(
                            '${user!.name} · ${user!.owner ? 'Chủ sân' : 'Khách hàng'}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Text(
                            'Dữ liệu SQL Server · Tự cập nhật mỗi 8 giây khi mở màn hình.',
                          ),
                          if (updated != null)
                            Text(
                              'Cập nhật: ${TimeOfDay.fromDateTime(updated!).format(context)}',
                            ),
                          if (!user!.owner) ...[
                            const SizedBox(height: 16),
                            if (venues.isNotEmpty)
                              DropdownButtonFormField<String>(
                                initialValue: venueId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Cơ sở',
                                ),
                                items: venues
                                    .map(
                                      (v) => DropdownMenuItem(
                                        value: v.id,
                                        child: Text(
                                          v.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: busy
                                    ? null
                                    : (v) {
                                        setState(() {
                                          venueId = v;
                                          courts = [];
                                        });
                                        refresh();
                                      },
                              ),
                            TextButton.icon(
                              onPressed: busy ? null : pickDay,
                              icon: const Icon(Icons.calendar_month),
                              label: Text('Ngày ${onlineDate(day)}'),
                            ),
                            for (final c in courts)
                              Card(
                                child: ListTile(
                                  title: Text(c.name),
                                  subtitle: Text(
                                    '${onlineMoney(c.price)}/giờ · ${c.slots.values.where((v) => v).length} giờ trống',
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Chọn giờ đặt sân',
                                    onPressed:
                                        busy || !c.slots.values.any((v) => v)
                                        ? null
                                        : () => book(c),
                                    icon: const Icon(Icons.add_circle_outline),
                                  ),
                                ),
                              ),
                            if (!busy && courts.isEmpty)
                              const Text('Chưa có sân trống để hiển thị.'),
                          ],
                          const SizedBox(height: 20),
                          Text(
                            user!.owner
                                ? 'Lịch đặt tại sân của tôi'
                                : 'Lịch đặt của tôi',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          if (bookings.isEmpty && !busy)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('Chưa có lịch đặt trực tuyến.'),
                            ),
                          for (final b in bookings)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sân #${b.courtId} · ${onlineDate(b.date)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '${b.startHour}:00 – ${b.startHour + b.hours}:00',
                                    ),
                                    Text('${b.name} · ${b.phone}'),
                                    Text(onlineMoney(b.total)),
                                    Text(b.statusLabel),
                                    Text(
                                      'Mã đặt: ${b.id}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    if (user!.owner &&
                                        !b.transfer &&
                                        !b.paid &&
                                        b.endUtc.isAfter(
                                          DateTime.now().toUtc(),
                                        ))
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: FilledButton.icon(
                                          onPressed: busy || childOpen
                                              ? null
                                              : () => receipt(b),
                                          icon: const Icon(
                                            Icons.payments_outlined,
                                          ),
                                          label: const Text(
                                            'Ghi nhận thu tại sân',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget loginView() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text(
        'Đăng nhập API',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const Text(
        'Đăng nhập để quản lý lịch đặt và theo dõi trạng thái của bạn.',
      ),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('online-identifier'),
        controller: identifier,
        enabled: !busy,
        decoration: const InputDecoration(
          labelText: 'Email hoặc số điện thoại',
        ),
      ),
      TextField(
        key: const ValueKey('online-password'),
        controller: password,
        enabled: !busy,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Mật khẩu'),
        onSubmitted: (_) {
          if (!busy) login();
        },
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: busy ? null : login,
        child: const Text('Đăng nhập trực tuyến'),
      ),
    ],
  );
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({
    required this.api,
    required this.court,
    required this.day,
    required this.user,
  });
  final OnlineApi api;
  final OnlineCourt court;
  final DateTime day;
  final OnlineUser user;
  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.user.name);
  final phone = TextEditingController();
  int hours = 1;
  int? start;
  bool busy = false, uncertain = false, blocked = false;
  String? error;
  Map<String, Object?>? pending;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (pending == null) {
      if (!form.currentState!.validate() || start == null) {
        setState(() => error = 'Vui lòng chọn giờ và kiểm tra thông tin.');
        return;
      }
      pending = {
        'requestId': const Uuid().v4(),
        'courtId': widget.court.id,
        'date': onlineDate(widget.day),
        'startHour': start,
        'hours': hours,
        'contactName': name.text.trim(),
        'contactPhone': phone.text.trim(),
        'expectedHourlyPrice': widget.court.price,
      };
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.create(pending!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đặt sân thành công. Thanh toán tại sân.'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        uncertain = e is OnlineFailure && e.uncertain;
        blocked = e is OnlineFailure && [401, 403, 409].contains(e.status);
        error = e is OnlineFailure
            ? e.message
            : 'Không đọc được kết quả. Kiểm tra lịch đặt trước khi đặt lại.';
        if (e is! OnlineFailure) uncertain = true;
        if (!uncertain && !blocked) pending = null;
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final starts = widget.court.slots.keys
        .where((h) => widget.court.fits(h, hours))
        .toList();
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Thông tin đặt sân')),
        body: SafeArea(
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('${widget.court.name} · ${onlineDate(widget.day)}'),
                DropdownButtonFormField<int>(
                  initialValue: hours,
                  decoration: const InputDecoration(labelText: 'Số giờ'),
                  items: [1, 2, 3, 4]
                      .map(
                        (n) =>
                            DropdownMenuItem(value: n, child: Text('$n giờ')),
                      )
                      .toList(),
                  onChanged: busy || pending != null
                      ? null
                      : (v) => setState(() {
                          hours = v!;
                          start = null;
                        }),
                ),
                DropdownButtonFormField<int>(
                  key: ValueKey(hours),
                  initialValue: start,
                  decoration: const InputDecoration(labelText: 'Giờ bắt đầu'),
                  items: starts
                      .map(
                        (h) => DropdownMenuItem(
                          value: h,
                          child: Text('$h:00 – ${h + hours}:00'),
                        ),
                      )
                      .toList(),
                  onChanged: busy || pending != null
                      ? null
                      : (v) => setState(() => start = v),
                ),
                TextFormField(
                  controller: name,
                  enabled: !busy && pending == null,
                  decoration: const InputDecoration(
                    labelText: 'Họ tên liên hệ',
                  ),
                  validator: (v) =>
                      (v?.trim().length ?? 0) < 2 ||
                          (v?.trim().length ?? 0) > 60
                      ? 'Nhập họ tên từ 2 đến 60 ký tự.'
                      : null,
                ),
                TextFormField(
                  controller: phone,
                  enabled: !busy && pending == null,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Số điện thoại'),
                  validator: (v) =>
                      RegExp(r'^0[35789]\d{8}$').hasMatch(v?.trim() ?? '')
                      ? null
                      : 'Nhập số điện thoại Việt Nam gồm 10 chữ số.',
                ),
                const SizedBox(height: 20),
                Text('Tổng tiền: ${onlineMoney(widget.court.price * hours)}'),
                const Text(
                  'Thanh toán tại sân. Giá và giờ trống sẽ được máy chủ kiểm tra lại khi xác nhận.',
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (uncertain)
                  const Text(
                    'Yêu cầu có thể đã được lưu. Bấm thử lại để kiểm tra cùng mã yêu cầu, hoặc quay lại xem lịch đặt.',
                  ),
                if (blocked)
                  const Text(
                    'Quay lại danh sách và tải lại trước khi tiếp tục.',
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy || blocked ? null : submit,
                  child: Text(
                    busy
                        ? 'Đang xử lý…'
                        : uncertain
                        ? 'Thử lại cùng yêu cầu'
                        : 'Xác nhận đặt sân',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
