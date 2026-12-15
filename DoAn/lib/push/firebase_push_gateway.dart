import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'push_device.dart';

@pragma('vm:entry-point')
Future<void> sportMatchBackgroundMessage(RemoteMessage message) async {
  // The provider renders the generic notification; do not render it a second time here.
  await Firebase.initializeApp();
}

class FirebasePushGateway implements PushDeviceGateway {
  final _local = FlutterLocalNotificationsPlugin();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  FirebaseMessaging? _messaging;
  bool _ready = false;
  String? _target;
  String? _project;
  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  @override
  String? get projectId => _project;
  @override
  Future<bool> initialize({
    required void Function() tokenChanged,
    required void Function(PushTap) foreground,
    required void Function(PushTap) opened,
  }) async {
    if (!supported) return false;
    if (_ready) return true;
    try {
      final app = await Firebase.initializeApp().timeout(
        const Duration(seconds: 8),
      );
      _project = app.options.projectId;
      _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(sportMatchBackgroundMessage);
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_booking_notification'),
        ),
        onDidReceiveNotificationResponse: (response) {
          try {
            final data = jsonDecode(response.payload ?? '') as Map;
            final tap = PushTap.parse(Map<String, dynamic>.from(data));
            if (tap != null) opened(tap);
          } catch (_) {}
        },
      );
      await _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              'sportmatch_updates',
              'Cập nhật SportMatch',
              description: 'Cập nhật lịch đặt, tin nhắn và thông báo tài khoản',
              importance: Importance.high,
            ),
          );
      _subscriptions.add(
        _messaging!.onRegistered.listen((target) {
          final changed = _target != target;
          _target = target;
          if (changed) tokenChanged();
        }, onError: (Object _) {}),
      );
      _subscriptions.add(
        FirebaseMessaging.onMessage.listen((m) {
          final tap = PushTap.parse(m.data);
          if (tap != null) foreground(tap);
        }),
      );
      _subscriptions.add(
        FirebaseMessaging.onMessageOpenedApp.listen((m) {
          final tap = PushTap.parse(m.data);
          if (tap != null) opened(tap);
        }),
      );
      _ready = true;
      final launch = await _messaging!.getInitialMessage();
      if (launch != null) {
        final tap = PushTap.parse(launch.data);
        if (tap != null) opened(tap);
      }
      final localLaunch = await _local.getNotificationAppLaunchDetails();
      if (localLaunch?.didNotificationLaunchApp == true) {
        try {
          final data = jsonDecode(
            localLaunch?.notificationResponse?.payload ?? '',
          ) as Map;
          final tap = PushTap.parse(Map<String, dynamic>.from(data));
          if (tap != null) opened(tap);
        } catch (_) {}
      }
      return true;
    } catch (_) {
      _ready = false;
      for (final subscription in _subscriptions) {
        await subscription.cancel();
      }
      _subscriptions.clear();
      return false;
    }
  }

  @override
  Future<bool> permission({bool request = false}) async {
    if (!_ready) return false;
    final settings = request
        ? await _messaging!.requestPermission()
        : await _messaging!.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> token() async {
    if (!_ready) return null;
    await _messaging!.setAutoInitEnabled(true);
    final registered = _messaging!.onRegistered.first.timeout(
      const Duration(seconds: 12),
    );
    final results = await Future.wait<Object?>([
      registered,
      _messaging!.register().timeout(const Duration(seconds: 12)),
    ]);
    return results.first as String?;
  }

  @override
  Future<void> forgetToken() async {
    if (!_ready) return;
    await _messaging!.setAutoInitEnabled(false);
    _target = null;
    await _messaging!.unregister().timeout(const Duration(seconds: 12));
  }

  @override
  Future<void> show(PushTap message) async {
    if (!_ready) return;
    final id =
        int.parse(
          message.noticeId.replaceAll('-', '').substring(0, 7),
          radix: 16,
        ) +
        1000000000;
    await _local.show(
      id: id,
      title: 'SportMatch',
      body: 'Bạn có thông báo mới. Mở ứng dụng để xem chi tiết.',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'sportmatch_updates',
          'Cập nhật SportMatch',
          tag: 'sportmatch:${message.noticeId.replaceAll('-', '')}',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          icon: 'ic_booking_notification',
          onlyAlertOnce: true,
        ),
      ),
      payload: jsonEncode(message.toJson()),
    );
  }

  @override
  Future<void> clearDisplayed() async {
    if (!_ready) return;
    for (final notice in await _local.getActiveNotifications()) {
      if (notice.tag?.startsWith('sportmatch:') == true && notice.id != null) {
        await _local.cancel(id: notice.id!, tag: notice.tag);
      }
    }
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
  }
}
