import '../auth/google_login_gateway.dart';

import 'package:signalr_netcore/signalr_client.dart' as signalr;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../demo/demo_cancellation_policy.dart';
part 'media_api.dart';
part 'voucher_api.dart';
part 'role_completion_api.dart';
part 'booking_payments_api.dart';
part 'review_api.dart';
part 'shift_work_api.dart';
part 'social_api.dart';
part 'tournament_api.dart';
part 'engagement_api.dart';
part 'communication_api.dart';
part 'realtime_api.dart';
part 'push_api.dart';
part 'firebase_auth_api.dart';

const onlineBaseUrl = String.fromEnvironment('API_BASE_URL');

class OnlineFailure implements Exception {
  const OnlineFailure(
    this.message, {
    this.status,
    this.uncertain = false,
    this.code,
  });
  final String message;
  final String? code;
  final int? status;
  final bool uncertain;
  @override
  String toString() => message;
}

class OnlineUser {
  const OnlineUser(
    this.id,
    this.name,
    this.role, [
    this.identifier = '',
    this.permissions = const [],
    this.venueIds = const [],
    this.phone,
    this.email,
    this.birthYear,
    this.profileRevision = '',
    this.recoveryConfigured = false,
    this.registeredAt,
    this.avatarFileId,
    this.hasLocalPassword = true,
  ]);
  factory OnlineUser.fromJson(Map<String, dynamic> j) => OnlineUser(
    j['id'] as String,
    j['displayName'] as String,
    j['role'] as String,
    j['identifier'] as String? ?? '',
    (j['permissions'] as List? ?? []).cast<String>(),
    (j['venueIds'] as List? ?? []).cast<String>(),
    j.containsKey('phone') ? j['phone'] as String? ?? '' : null,
    j['email'] as String?,
    j['birthYear'] as int?,
    j['revision'] as String? ?? '',
    j['recoveryConfigured'] as bool? ?? false,
    DateTime.tryParse(j['registeredAt'] as String? ?? ''),
    j['avatarFileId'] as String?,
    j['hasLocalPassword'] as bool? ?? true,
  );
  final String id, name, role;
  final String identifier;
  final List<String> permissions, venueIds;
  final String? phone, email;
  final int? birthYear;
  final String profileRevision;
  final String? avatarFileId;
  final bool recoveryConfigured, hasLocalPassword;
  final DateTime? registeredAt;
  bool get owner => role == 'owner';
  bool get employee => role == 'employee';
  bool can(String permission, [String? venue]) =>
      owner ||
      employee &&
          permissions.contains(permission) &&
          (venue == null || venueIds.contains(venue));
}

class OnlineVenue {
  const OnlineVenue(
    this.id,
    this.name, {
    this.address = '',
    this.sport = 'Cầu lông',
    this.phone = '',
    this.openHour = 6,
    this.closeHour = 22,
    this.active = true,
    this.revision = '',
    this.reviewState = 'approved',
    this.reviewNote = '',
    this.hasPublished = true,
    this.adminSuspended = false,
    this.draft,
    this.price,
    this.courtCount = 0,
    this.rating,
    this.reviewCount = 0,
    this.coverFileId,
    this.photoIds = const [],
    this.courts = const [],
    this.blocks = const [],
    this.cancellationPolicy = const CancellationPolicy.standard(),
  });
  factory OnlineVenue.fromJson(Map<String, dynamic> j) => OnlineVenue(
    j['id'] as String,
    j['name'] as String,
    address: j['address'] as String? ?? '',
    sport: j['sport'] as String? ?? 'Cầu lông',
    phone: j['phone'] as String? ?? '',
    openHour: j['openHour'] as int? ?? 6,
    closeHour: j['closeHour'] as int? ?? 22,
    active: j['active'] as bool? ?? true,
    revision: j['revision'] as String? ?? '',
    reviewState: j['reviewState'] as String? ?? 'approved',
    reviewNote: j['reviewNote'] as String? ?? '',
    hasPublished: j['hasPublished'] as bool? ?? true,
    adminSuspended: j['adminSuspended'] as bool? ?? false,
    draft: j['draft'] as Map<String, dynamic>?,
    price: j['pricePerHour'] as int?,
    courtCount: j['courtCount'] as int? ?? 0,
    rating: (j['rating'] as num?)?.toDouble(),
    reviewCount: j['reviewCount'] as int? ?? 0,
    coverFileId: j['coverFileId'] as String?,
    photoIds: (j['photoIds'] as List? ?? []).cast<String>(),
    courts: (j['courts'] as List? ?? [])
        .cast<Map<String, dynamic>>()
        .map(OnlineCourt.fromJson)
        .toList(),
    blocks: (j['blocks'] as List? ?? []).cast<Map<String, dynamic>>(),
    cancellationPolicy: j['cancellationPolicy'] is Map
        ? CancellationPolicy.fromJson(
            Map<String, dynamic>.from(j['cancellationPolicy'] as Map),
          )
        : const CancellationPolicy.standard(),
  );
  final String id, name;
  final String reviewState, reviewNote;
  final bool hasPublished, adminSuspended;
  final Map<String, dynamic>? draft;
  final String? coverFileId;
  final List<String> photoIds;
  final String address, sport, phone, revision;
  final int openHour, closeHour, courtCount, reviewCount;
  final double? rating;
  final bool active;
  final int? price;
  final List<OnlineCourt> courts;
  final List<Map<String, dynamic>> blocks;
  final CancellationPolicy cancellationPolicy;
}

class OnlineCourt {
  OnlineCourt.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = j['name'] as String,
      price = j['pricePerHour'] as int,
      active = j['active'] as bool? ?? true,
      revision = j['revision'] as String? ?? '',
      bands = (j['bands'] as List? ?? []).cast<Map<String, dynamic>>(),
      prices = {
        for (final slot
            in (j['slots'] as List? ?? []).cast<Map<String, dynamic>>())
          slot['hour'] as int:
              slot['price'] as int? ?? j['pricePerHour'] as int,
      },
      slots = {
        for (final slot
            in (j['slots'] as List? ?? []).cast<Map<String, dynamic>>())
          slot['hour'] as int: slot['available'] as bool,
      };
  final int id, price;
  final String name;
  final Map<int, bool> slots;
  final bool active;
  final String revision;
  final List<Map<String, dynamic>> bands;
  final Map<int, int> prices;
  List<int> rates(int start, int hours) =>
      List.generate(hours, (i) => prices[start + i] ?? price);
  bool fits(int start, int hours) =>
      List.generate(hours, (i) => start + i).every((h) => slots[h] == true);
}

class OnlineBooking {
  OnlineBooking.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      courtId = j['courtId'] as int,
      date = DateTime.parse(j['date'] as String),
      startHour = j['startHour'] as int,
      hours = j['hours'] as int,
      total = j['total'] as int,
      subtotal = j['subtotal'] as int? ?? j['total'] as int,
      discount = j['discount'] as int? ?? 0,
      voucherCode = j['voucherCode'] as String?,
      voucherTitle = j['voucherTitle'] as String?,
      name = j['contactName'] as String,
      phone = j['contactPhone'] as String,
      attendance = j['attendance'] as String? ?? 'pending',
      paid = j['paid'] as bool? ?? j['status'] == 'paid_at_venue',
      paymentMethod = j['paymentMethod'] as String? ?? 'onsite',
      paymentState = j['paymentState'] as String? ?? 'unpaid',
      payment = j['payment'] is Map
          ? Map<String, dynamic>.from(j['payment'] as Map)
          : null,
      cancelled = j['status'] == 'cancelled',
      canRequestCancellation = j['canRequestCancellation'] as bool? ?? false,
      cancellationStatus = j['cancellationStatus'] as String? ?? 'none',
      cancellationReason = j['cancellationReason'] as String? ?? '',
      cancellationReviewNote = j['cancellationReviewNote'] as String? ?? '',
      refundAmount = j['refundAmount'] as int? ?? 0,
      estimatedRefundAmount = j['estimatedRefundAmount'] as int?,
      refundStatus = j['refundStatus'] as String? ?? 'none',
      refundMethod = j['refundMethod'] as String? ?? '',
      refundReference = j['refundReference'] as String? ?? '',
      cancellationPolicy = j['cancellationPolicy'] is Map
          ? CancellationPolicy.fromJson(
              Map<String, dynamic>.from(j['cancellationPolicy'] as Map),
            )
          : const CancellationPolicy.standard(),
      revision = j['revision'] as String,
      venueId = j['venueId'] as String? ?? 'cong-thuong-api',
      venueName =
          j['venueName'] as String? ?? 'Sân Cầu Lông Đại Học Công Thương',
      venueAddress =
          j['venueAddress'] as String? ??
          '73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM',
      sport = j['sport'] as String? ?? 'Cầu lông',
      courtName = j['courtName'] as String? ?? '';
  // Old API responses remain readable while the server is upgraded.
  final int subtotal, discount;
  final String? voucherCode, voucherTitle;
  final String paymentMethod, paymentState;
  final Map<String, dynamic>? payment;
  bool get transfer => paymentMethod == 'transfer';
  final String id, name, phone, revision, attendance;
  final String venueId, venueName, venueAddress, sport, courtName;
  final DateTime date;
  final int courtId, startHour, hours, total;
  final bool paid;
  final bool cancelled, canRequestCancellation;
  final String cancellationStatus,
      cancellationReason,
      cancellationReviewNote,
      refundStatus,
      refundMethod,
      refundReference;
  final int refundAmount;
  final int? estimatedRefundAmount;
  final CancellationPolicy cancellationPolicy;
  DateTime get startUtc => endUtc.subtract(Duration(hours: hours));
  String get statusLabel => cancelled
      ? refundStatus == 'pending'
            ? 'Đã hủy · Chờ hoàn tiền'
            : refundStatus == 'completed'
            ? 'Đã hủy · Đã hoàn tiền'
            : 'Đã hủy'
      : cancellationStatus == 'requested'
      ? 'Đang chờ duyệt hủy'
      : paid
      ? transfer
            ? 'Đã xác nhận chuyển khoản'
            : 'Đã thu tại sân'
      : transfer
      ? const {
              'awaiting_proof': 'Chờ gửi minh chứng',
              'pending': 'Chờ kiểm tra chuyển khoản',
              'rejected': 'Cần bổ sung minh chứng',
            }[paymentState] ??
            'Chờ thanh toán chuyển khoản'
      : 'Chưa thu · Thanh toán tại sân';
  DateTime get endUtc => DateTime.utc(
    date.year,
    date.month,
    date.day,
    startHour + hours,
  ).subtract(const Duration(hours: 7));
}

class OnlineApi {
  OnlineApi({
    required String baseUrl,
    http.Client? client,
    bool? realtimeEnabled,
    this.timeout = const Duration(seconds: 12),
    bool allowInsecureHttp = false,
  }) : base = Uri.parse(baseUrl.trim()),
       realtimeEnabled = realtimeEnabled ?? client == null,
       _client = client ?? http.Client() {
    if (!base.hasAuthority ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !['https', if (allowInsecureHttp) 'http'].contains(base.scheme)) {
      throw const OnlineFailure(
        'Địa chỉ API không hợp lệ hoặc cần dùng HTTPS.',
      );
    }
  }
  // Custom HTTP clients must explicitly opt in because SignalR owns a separate transport.
  final bool realtimeEnabled;
  final Uri base;
  final http.Client _client;
  final Duration timeout;
  String? _token;
  Map<String, dynamic>? sessionGrant;
  DateTime? _accessExpiry;
  Future<void> Function()? sessionRenewer;
  void Function(Map<String, dynamic>)? onSessionCreated;
  void Function(Map<String, dynamic>?)? onSessionCleared;
  void Function()? onSessionInvalid;
  Future<void>? _renewing;
  int get authGeneration => _authGeneration;
  void installSession(Map<String, dynamic> value) {
    _token = value['accessToken'] as String;
    _accessExpiry = value['expiresIn'] is num
        ? DateTime.now().add(
            Duration(seconds: (value['expiresIn'] as num).toInt()),
          )
        : null;
    if (value['refreshToken'] is String) {
      sessionGrant = Map<String, dynamic>.from(value)..remove('accessToken');
      onSessionCreated?.call(sessionGrant!);
    }
  }

  Future<void> ensureSession() async {
    if (sessionRenewer == null) return;
    if (_renewing != null) return _renewing!;
    final task = sessionRenewer!();
    _renewing = task;
    try {
      await task;
    } finally {
      if (identical(_renewing, task)) _renewing = null;
    }
  }

  int _authGeneration = 0;
  bool _closed = false;

  void logout() {
    _authGeneration++;
    final previous = sessionGrant;
    sessionGrant = null;
    _accessExpiry = null;
    _renewing = null;
    _token = null;
    onSessionCleared?.call(previous);
  }

  void close() {
    _closed = true;
    logout();
    _client.close();
  }

  Future<dynamic> _request(
    String method,
    String path, [
    Map<String, Object?>? body,
    bool allowRefresh = true,
  ]) async {
    if (_closed) throw const OnlineFailure('Phiên kết nối đã đóng.');
    final generation = _authGeneration;
    final anonymous =
        path.startsWith('api/auth/session/refresh') ||
        path == 'api/auth/session/logout' ||
        const {
          'api/auth/login',
          'api/auth/firebase',
          'api/auth/register',
          'api/auth/reset-password',
        }.contains(path);
    if (!anonymous &&
        _token != null &&
        _accessExpiry != null &&
        _accessExpiry!.isBefore(
          DateTime.now().add(const Duration(seconds: 30)),
        ) &&
        allowRefresh) {
      await ensureSession();
      if (generation != _authGeneration) {
        throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
      }
    }
    final endpoint = base.replace(
      path: '${base.path.replaceAll(RegExp(r'/$'), '')}/$path'.split('?').first,
      query: path.contains('?') ? path.split('?').last : null,
    );
    final request = http.Request(method, endpoint);
    request.headers['Accept'] = 'application/json';
    if (_token != null &&
        !anonymous &&
        !const {
          'api/auth/login',
          'api/auth/firebase',
          'api/auth/register',
          'api/auth/reset-password',
        }.contains(path)) {
      request.headers['Authorization'] = 'Bearer $_token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    try {
      final response = await (() async => http.Response.fromStream(
        await _client.send(request),
      ))().timeout(timeout);
      // Enrollment receipts contain only a binding ID; PushSync needs it to release a late registration.
      if (!anonymous &&
          generation != _authGeneration &&
          path != 'api/push/devices') {
        throw const OnlineFailure(
          'Phiên tài khoản đã thay đổi.',
          code: 'session_changed',
        );
      }
      dynamic data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        data = null;
      }
      if (response.statusCode == 401 &&
          !anonymous &&
          generation == _authGeneration &&
          _token != null) {
        final revoked = data is Map && data['code'] != null;
        if (allowRefresh && !revoked && sessionRenewer != null) {
          await ensureSession();
          if (generation != _authGeneration) {
            throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
          }
          return await _request(
            method,
            path,
            body == null
                ? null
                : Map<String, Object?>.from(jsonDecode(request.body) as Map),
            false,
          );
        }
        if (!revoked || data['code'] == 'session_expired') {
          onSessionInvalid?.call();
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final status = response.statusCode;
        final message = switch (status) {
          401 =>
            path == 'api/auth/login'
                ? 'Tài khoản hoặc mật khẩu không đúng.'
                : 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
          403 => 'Tài khoản không có quyền thực hiện thao tác này.',
          404 => 'Không tìm thấy dữ liệu hoặc không có quyền truy cập.',
          429 => 'Bạn thao tác quá nhiều. Vui lòng thử lại sau một phút.',
          _ =>
            data is Map && data['message'] is String
                ? data['message'] as String
                : status == 400
                ? 'Kiểm tra lại thông tin đã nhập.'
                : 'Máy chủ chưa xử lý được yêu cầu. Vui lòng thử lại.',
        };
        throw OnlineFailure(
          message,
          status: status,
          uncertain: status >= 500,
          code: data is Map && data['code'] is String
              ? data['code'] as String
              : null,
        );
      }
      if (data == null) {
        throw const OnlineFailure(
          'Phản hồi từ máy chủ không hợp lệ.',
          uncertain: true,
        );
      }
      return data;
    } on TimeoutException {
      throw const OnlineFailure(
        'Chưa nhận được kết quả từ máy chủ. Vui lòng thử lại.',
        uncertain: true,
      );
    } on http.ClientException {
      throw const OnlineFailure(
        'Không kết nối được API. Kiểm tra mạng và máy chủ.',
        uncertain: true,
      );
    }
  }

  Future<OnlineUser> login(String identifier, String password) async {
    logout();
    final generation = _authGeneration;
    final result = await _request('POST', 'api/auth/login', {
      'identifier': identifier.trim(),
      'password': password,
    }) as Map<String, dynamic>;
    if (generation != _authGeneration || _closed) {
      throw const OnlineFailure('Phiên đăng nhập đã thay đổi.');
    }
    installSession(Map<String, dynamic>.from(result));
    try {
      final me = await _request('GET', 'api/auth/me') as Map<String, dynamic>;
      if (generation != _authGeneration || _closed) {
        throw const OnlineFailure('Phiên đăng nhập đã thay đổi.');
      }
      return OnlineUser.fromJson(me);
    } catch (_) {
      if (generation == _authGeneration) logout();
      rethrow;
    }
  }

  Future<OnlineUser> registerAccount(Map<String, Object?> input) async =>
      OnlineUser.fromJson(
        await _request('POST', 'api/auth/register', input)
            as Map<String, dynamic>,
      );
  Future<OnlineUser> saveProfile(Map<String, Object?> input) async =>
      OnlineUser.fromJson(
        await _request('PUT', 'api/auth/profile', input)
            as Map<String, dynamic>,
      );
  Future<void> changeAccountPassword(String current, String next) async {
    await _request('POST', 'api/auth/change-password', {
      'currentPassword': current,
      'newPassword': next,
    });
  }

  Future<OnlineUser> setRecoveryCode(
    String password,
    String code,
    String revision,
  ) async => OnlineUser.fromJson(
    await _request('POST', 'api/auth/recovery-code', {
      'currentPassword': password,
      'newRecoveryCode': code,
      'revision': revision,
    }) as Map<String, dynamic>,
  );
  Future<void> resetAccountPassword(Map<String, Object?> input) async {
    await _request('POST', 'api/auth/reset-password', input);
  }

  Future<OnlineUser> me() async => OnlineUser.fromJson(
    await _request('GET', 'api/auth/me') as Map<String, dynamic>,
  );
  Future<List<Map<String, dynamic>>> staff() async =>
      (await _request('GET', 'api/owner/employees') as List)
          .cast<Map<String, dynamic>>();
  Future<void> saveStaff(String? id, Map<String, Object?> input) async {
    await _request(
      id == null ? 'POST' : 'PUT',
      id == null ? 'api/owner/employees' : 'api/owner/employees/$id',
      input,
    );
  }

  Future<List<Map<String, dynamic>>> shifts() async =>
      (await _request('GET', 'api/staff/shifts') as List)
          .cast<Map<String, dynamic>>();
  Future<void> assignShift(Map<String, Object?> input) async {
    await _request('POST', 'api/staff/shifts', input);
  }

  Future<void> cancelShift(String id, String revision) async {
    await _request(
      'DELETE',
      'api/staff/shifts/$id?revision=${Uri.encodeComponent(revision)}',
    );
  }

  Future<Map<String, dynamic>> revenue(
    DateTime from,
    DateTime to, [
    String? venue,
  ]) async => await _request(
    'GET',
    'api/reports/revenue?from=${from.toIso8601String().substring(0, 10)}&to=${to.toIso8601String().substring(0, 10)}${venue == null ? '' : '&venue=${Uri.encodeComponent(venue)}'}',
  ) as Map<String, dynamic>;

  Future<List<OnlineVenue>> venues() async =>
      (await _request('GET', 'api/venues') as List)
          .cast<Map<String, dynamic>>()
          .map(OnlineVenue.fromJson)
          .toList();
  Future<List<OnlineVenue>> ownerVenues() async =>
      (await _request('GET', 'api/owner/venues') as List)
          .cast<Map<String, dynamic>>()
          .map(OnlineVenue.fromJson)
          .toList();
  Future<OnlineVenue> saveVenue(String? id, Map<String, Object?> input) async =>
      OnlineVenue.fromJson(
        await _request(
          id == null ? 'POST' : 'PUT',
          id == null
              ? 'api/owner/venues'
              : 'api/owner/venues/${Uri.encodeComponent(id)}',
          input,
        ) as Map<String, dynamic>,
      );
  Future<OnlineVenue> saveCourt(
    String venue,
    int? id,
    Map<String, Object?> input,
  ) async => OnlineVenue.fromJson(
    await _request(
      id == null ? 'POST' : 'PUT',
      'api/owner/venues/${Uri.encodeComponent(venue)}/courts${id == null ? '' : '/$id'}',
      input,
    ) as Map<String, dynamic>,
  );
  Future<OnlineVenue> savePrices(
    String venue,
    int court,
    Map<String, Object?> input,
  ) async => OnlineVenue.fromJson(
    await _request(
      'PUT',
      'api/owner/venues/${Uri.encodeComponent(venue)}/courts/$court/prices',
      input,
    ) as Map<String, dynamic>,
  );
  Future<OnlineVenue> block(String venue, Map<String, Object?> input) async =>
      OnlineVenue.fromJson(
        await _request(
          'POST',
          'api/owner/venues/${Uri.encodeComponent(venue)}/blocks',
          input,
        ) as Map<String, dynamic>,
      );
  Future<OnlineVenue> unblock(
    String venue,
    String id,
    String revision,
  ) async => OnlineVenue.fromJson(
    await _request(
      'DELETE',
      'api/owner/venues/${Uri.encodeComponent(venue)}/blocks/$id?revision=${Uri.encodeQueryComponent(revision)}',
    ) as Map<String, dynamic>,
  );
  Future<List<OnlineBooking>> bookings() async =>
      (await _request('GET', 'api/bookings') as List)
          .cast<Map<String, dynamic>>()
          .map(OnlineBooking.fromJson)
          .toList();
  Future<List<OnlineCourt>> availability(String venue, String date) async {
    final result = await _request(
      'GET',
      'api/venues/${Uri.encodeComponent(venue)}/availability?date=$date',
    ) as Map<String, dynamic>;
    return (result['courts'] as List)
        .cast<Map<String, dynamic>>()
        .map(OnlineCourt.fromJson)
        .toList();
  }

  Future<OnlineBooking> create(Map<String, Object?> input) async =>
      OnlineBooking.fromJson(
        await _request('POST', 'api/bookings', input) as Map<String, dynamic>,
      );
  Future<OnlineBooking> cancellationAction(
    String id,
    String action,
    Map<String, Object?> input,
  ) async => OnlineBooking.fromJson(
    await _request('POST', 'api/bookings/$id/$action', input)
        as Map<String, dynamic>,
  );
  Future<OnlineVenue> saveCancellationPolicy(
    String id,
    Map<String, Object?> input,
  ) async => OnlineVenue.fromJson(
    await _request(
      'PUT',
      'api/owner/venues/${Uri.encodeComponent(id)}/cancellation-policy',
      input,
    ) as Map<String, dynamic>,
  );
  Future<OnlineBooking> recordReceipt(OnlineBooking booking) async =>
      OnlineBooking.fromJson(
        await _request('POST', 'api/bookings/${booking.id}/onsite-payment', {
          'revision': booking.revision,
        }) as Map<String, dynamic>,
      );
}
