import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uuid/uuid.dart';
import 'package:test_do_an/auth/demo_session.dart';
import 'package:test_do_an/online/booking_sync.dart';
import 'package:test_do_an/online/online_api.dart';
import 'package:test_do_an/push/firebase_push_gateway.dart';
import 'package:test_do_an/push/push_device.dart';
import 'package:test_do_an/push/push_sync.dart';
import 'package:test_do_an/push/push_views.dart';

class _TransientDeviceStore implements PushDeviceStore {
  PushInstallation? value;
  @override
  Future<PushInstallation?> read() async => value;
  @override
  Future<void> save(PushInstallation value) async {
    this.value = value;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real Firebase foreground delivery and authenticated notice detail',
    (tester) async {
      const enabled = bool.fromEnvironment('LIVE_STEP10');
      if (!enabled) return;
      final sync = BookingSync(
        OnlineApi(
          baseUrl: const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://10.0.2.2:5006',
          ),
          allowInsecureHttp: true,
          realtimeEnabled: false,
        ),
      );
      final gateway = FirebasePushGateway();
      final push = PushSync(
        sync,
        gateway: gateway,
        store: _TransientDeviceStore(),
      );
      final session = DemoSession(bookingSync: sync, push: push);
      StreamSubscription<RemoteMessage>? receiver;
      bool? originalEnabled;
      try {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Text(
                  'SportMatch: kiểm thử Firebase thật\nNếu được hỏi, hãy cho phép thông báo.',
                ),
              ),
            ),
          ),
        );
        await sync.login('demo@nvh.vn', 'Demo1234', owner: false);
        final original = await sync.api.pushRequest('GET', 'status');
        originalEnabled = original['enabled'] == true;
        expect(
          original['ready'],
          isTrue,
          reason: 'API must load the real service account',
        );
        debugPrint('LIVE_FCM: server configured; initializing Android SDK');
        await push.start();
        await push.refresh();
        expect(
          push.nativeReady,
          isTrue,
          reason: 'Android Firebase configuration must initialize',
        );
        if (!await gateway.permission()) {
          debugPrint(
            'LIVE_FCM: USER_PERMISSION_REQUIRED — tap Allow on the emulator',
          );
        }
        await push.setEnabled(true);
        await push.refresh();
        expect(
          push.allowedPermission,
          isTrue,
          reason: 'User must grant Android notification permission',
        );
        expect(
          push.registered,
          isTrue,
          reason: 'Firebase target registration failed: ${push.error}',
        );
        debugPrint(
          'LIVE_FCM: real device enrolled; requesting own-account test notice',
        );
        final id = const Uuid().v4();
        final received = Completer<RemoteMessage>();
        receiver = FirebaseMessaging.onMessage.listen((message) {
          if (message.data['noticeId'] == id && !received.isCompleted) {
            received.complete(message);
          }
        });
        final queued = await sync.api.pushRequest('POST', 'test', {
          'requestId': id,
        });
        expect(queued['state'], 'queued');
        final message = await received.future.timeout(
          const Duration(seconds: 90),
        );
        expect(message.data['kind'], 'sportmatch_notice');
        expect(message.data['bindingId'], push.installation!.binding);
        debugPrint(
          'LIVE_FCM: RECEIVED_FROM_FIREBASE — matching notice and device binding',
        );
        final local = FlutterLocalNotificationsPlugin();
        var visible = false;
        for (var attempt = 0; attempt < 20; attempt++) {
          final active = await local.getActiveNotifications();
          visible = active.any(
            (n) => n.tag == 'sportmatch:${id.replaceAll('-', '')}',
          );
          if (visible) break;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        expect(
          visible,
          isTrue,
          reason: 'Foreground notification must be rendered by the production gateway',
        );
        debugPrint('LIVE_FCM: Android notification displayed');
        await tester.pumpWidget(
          MaterialApp(
            home: ServerPushNoticeScreen(session: session, id: id),
          ),
        );
        for (var attempt = 0; attempt < 30; attempt++) {
          await tester.pump(const Duration(milliseconds: 200));
          if (find.text('Kiểm tra thông báo đẩy').evaluate().isNotEmpty) break;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(find.text('Kiểm tra thông báo đẩy'), findsOneWidget);
        debugPrint('LIVE_FCM: authenticated notice detail loaded from SQL API');
        final notice = await sync.api.pushRequest('GET', 'notices/$id');
        expect(notice['readAt'], isNotNull);
        debugPrint(
          'LIVE_FCM: PASS real foreground delivery, native display, detail and read receipt',
        );
      } finally {
        await receiver?.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        if (originalEnabled == false && push.authenticated) {
          await push.refresh();
          await push.setEnabled(false);
        }
        sync.clear();
        await push.refresh();
        session.dispose();
      }
    },
    skip: !const bool.fromEnvironment('LIVE_STEP10'),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
