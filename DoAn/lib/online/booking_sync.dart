import '../auth/google_login_gateway.dart';
import 'realtime_sync.dart';

import 'package:flutter/foundation.dart';

import 'online_api.dart';
import '../booking/demo_booking.dart';

/// Transient server data. Never written into the demo snapshot or payment log.
class BookingSync extends ChangeNotifier {
  BookingSync(this.api, {LiveConnectionFactory? realtimeFactory}) {
    realtime = RealtimeSync(this, factory: realtimeFactory);
  }
  late final RealtimeSync realtime;
  final OnlineApi api;
  OnlineUser? user;
  List<OnlineBooking> bookings = [];
  List<OnlineCourt> courts = [];
  List<OnlineVenue> venues = [], managedVenues = [];
  String venueId = 'cong-thuong-api';
  String? loadedVenueId;
  OnlineVenue? get venue =>
      [...managedVenues, ...venues].where((v) => v.id == venueId).firstOrNull;
  String appVenueId(String id) => id == 'cong-thuong-api' ? 'cong-thuong' : id;
  String serverVenueId(String id) =>
      id.isEmpty || id == 'cong-thuong' ? 'cong-thuong-api' : id;
  bool isServerVenue(String id) =>
      id.isEmpty ||
      id == 'cong-thuong' ||
      venues.any((v) => v.id == id) ||
      managedVenues.any((v) => v.id == id);
  String? error;
  String? loadedDay;
  DateTime day = today();
  bool busy = false;
  int _generation = 0;
  int _sessionEpoch = 0;
  int get sessionEpoch => _sessionEpoch;
  bool _disposed = false;
  Future<void>? _inFlight;
  static DateTime today() {
    final d = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(d.year, d.month, d.day);
  }

  static String date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void clear() {
    _generation++;
    _sessionEpoch++;
    api.logout();
    user = null;
    bookings = [];
    courts = [];
    managedVenues = [];
    loadedDay = null;
    loadedVenueId = null;
    error = null;
    busy = false;
    _notify();
  }

  Future<OnlineUser> login(
    String identifier,
    String password, {
    required bool owner,
    bool employee = false,
    bool admin = false,
  }) async {
    clear();
    final version = _generation;
    final result = await api.login(identifier, password);
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên đăng nhập đã thay đổi.');
    }
    if (result.role !=
        (admin
            ? 'admin'
            : employee
            ? 'employee'
            : owner
            ? 'owner'
            : 'customer')) {
      clear();
      throw const OnlineFailure('Tài khoản không đúng vai trò đã chọn.');
    }
    user = result;
    _notify();
    return result;
  }

  Future<OnlineUser> signInFirebase(
    String token, {
    GoogleProfileInput? profile,
    String expectedRole = "customer",
  }) async {
    final version = _generation;
    final result = await api.loginFirebase(token, profile: profile);
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên đăng nhập đã thay đổi.');
    }
    if (result.role != expectedRole) {
      clear();
      throw const OnlineFailure(
        'Vui lòng đăng nhập tài khoản này tại khu vực dành cho vai trò của bạn.',
      );
    }
    user = result;
    _notify();
    return result;
  }

  Future<void> refresh([DateTime? selected, String? selectedVenue]) async {
    if (_disposed) {
      return;
    }
    if (selected != null) {
      day = DateTime(selected.year, selected.month, selected.day);
    }
    if (selectedVenue != null) venueId = serverVenueId(selectedVenue);
    if (_inFlight != null) {
      await _inFlight;
      if (_disposed || (loadedDay == date(day) && loadedVenueId == venueId)) {
        return;
      }
    }
    final task = _load();
    _inFlight = task;
    try {
      await task;
    } finally {
      if (identical(_inFlight, task)) _inFlight = null;
    }
  }

  Future<void> _load() async {
    final version = _generation, target = date(day), targetVenue = venueId;
    busy = true;
    _notify();
    try {
      final nextUser = user == null ? null : await api.me();
      final nextVenues = await api.venues();
      final nextManaged = user?.owner == true
          ? await api.ownerVenues()
          : <OnlineVenue>[];
      final nextCourts = nextUser?.role == 'admin' || nextUser?.employee == true
          ? <OnlineCourt>[]
          : await api.availability(targetVenue, target);
      final nextBookings =
          nextUser == null ||
              nextUser.role == 'admin' ||
              nextUser.employee && !nextUser.can('schedule')
          ? <OnlineBooking>[]
          : await api.bookings();
      if (_disposed || version != _generation) {
        return;
      }
      user = nextUser;
      courts = nextCourts;
      venues = nextVenues;
      managedVenues = nextManaged;
      loadedDay = target;
      loadedVenueId = targetVenue;
      bookings = nextBookings;
      error = null;
    } catch (e) {
      if (_disposed || version != _generation) {
        return;
      }
      if (e is OnlineFailure && e.status == 401) {
        clear();
        error = 'Phiên API đã hết hạn. Vui lòng đăng xuất và đăng nhập lại.';
      } else {
        error = e is OnlineFailure
            ? e.message
            : 'Không đọc được dữ liệu từ máy chủ.';
      }
    } finally {
      if (!_disposed && version == _generation) {
        busy = false;
        _notify();
      } else {
        _notify();
      }
    }
  }

  Future<void> refreshEngagementRatings() async {
    final actor = user?.id, epoch = sessionEpoch;
    final next = await api.venues();
    if (_disposed || user?.id != actor || sessionEpoch != epoch) {
      return;
    }
    venues = next;
    _notify();
  }

  void restoreAccount(OnlineUser value, int epoch) {
    if (_disposed || _sessionEpoch != epoch || user != null) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    user = value;
    _notify();
  }

  void replaceAccount(OnlineUser value) {
    if (user?.id != value.id) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    user = value;
    busy = false;
    _notify();
  }

  OnlineCourt? court(int number) =>
      number > 0 && number <= courts.length ? courts[number - 1] : null;
  List<DemoBooking> get calendarBookings => [
    for (final b in bookings)
      DemoBooking(
        id: b.id,
        owner: user?.identifier ?? '',
        court:
            (managedVenues
                        .where((v) => v.id == b.venueId)
                        .firstOrNull
                        ?.courts ??
                    courts)
                .indexWhere((c) => c.id == b.courtId) +
            1,
        start: DateTime(b.date.year, b.date.month, b.date.day, b.startHour),
        hours: b.hours,
        contact: b.name,
        phone: b.phone,
        rate: b.total ~/ b.hours,
        facilityId: b.venueId == 'cong-thuong-api' ? '' : b.venueId,
        venueName: b.venueName,
        venueAddress: b.venueAddress,
        sport: b.sport,
      )..cancelled = b.cancelled,
  ];
  bool available(int number, DateTime start, int hours) =>
      error == null &&
      loadedDay == date(start) &&
      loadedVenueId == venueId &&
      court(number)?.fits(start.hour, hours) == true;
  Future<OnlineBooking> create(Map<String, Object?> input) async {
    if (user?.role != 'customer') {
      throw const OnlineFailure('Vui lòng đăng nhập khách hàng để đặt sân.');
    }
    final version = _generation;
    final result = await api.create(input);
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    busy = false;
    bookings = [result, ...bookings.where((b) => b.id != result.id)];
    loadedDay = null;
    _notify();
    return result;
  }

  Future<void> manage(Future<OnlineVenue> Function() action) async {
    if (user?.owner != true) {
      throw const OnlineFailure('Vui lòng đăng nhập chủ sân.');
    }
    final version = _generation;
    final result = await action();
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    busy = false;
    managedVenues = [result, ...managedVenues.where((v) => v.id != result.id)];
    loadedDay = null;
    _notify();
    await refresh(null, result.id);
  }

  Future<void> receipt(OnlineBooking booking) async {
    if (user?.can('onsite', booking.venueId) != true) {
      throw const OnlineFailure('Bạn chưa được cấp quyền thu tại cơ sở này.');
    }
    final version = _generation;
    final result = await api.recordReceipt(booking);
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    busy = false;
    bookings = [
      for (final b in bookings)
        if (b.id == result.id) result else b,
    ];
    _notify();
  }

  Future<void> cancellationAction(
    String id,
    String action,
    Map<String, Object?> input,
  ) async {
    if (user == null) {
      throw const OnlineFailure('Vui lòng đăng nhập lại.');
    }
    final version = _generation;
    final result = await api.cancellationAction(id, action, input);
    if (_disposed || version != _generation) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    _generation++;
    busy = false;
    loadedDay = null;
    bookings = [result, ...bookings.where((b) => b.id != id)];
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    realtime.dispose();
    api.close();
    super.dispose();
  }
}
