

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:test_do_an/auth/demo_session.dart';
import 'package:test_do_an/auth/firebase_google_gateway.dart';
import 'package:test_do_an/online/booking_sync.dart';
import 'package:test_do_an/online/online_api.dart';
import 'package:test_do_an/screens/auth_screen.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'interactive real Google to SQL account login',
    (tester) async {
      final sync = BookingSync(
        OnlineApi(
          baseUrl: const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://10.0.2.2:5007',
          ),
          allowInsecureHttp: true,
          realtimeEnabled: false,
        ),
      );
      final session = DemoSession(
        bookingSync: sync,
        googleLogin: FirebaseGoogleGateway(),
      );
      bool? result;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      result = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute<bool>(
                          builder: (_) => AuthScreen(session: session),
                        ),
                      );
                    },
                    child: const Text('Kiểm thử đăng nhập Google'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Kiểm thử đăng nhập Google'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('auth-google-login')));
        debugPrint(
          'LIVE_GOOGLE: USER_ACTION_REQUIRED — choose your Google account on the emulator; complete contact profile if prompted. Credentials must be entered by the user.',
        );
        await tester.tap(find.byKey(const Key('auth-google-login')));
        final deadline = DateTime.now().add(const Duration(minutes: 7));
        while (result == null && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        expect(
          result,
          isTrue,
          reason: 'Complete the Google chooser and contact profile on the emulator.',
        );
        expect(FirebaseAuth.instance.currentUser, isNotNull);
        expect(sync.user?.role, 'customer');
        expect(sync.user?.phone, isNotEmpty);
        final me = await sync.api.me();
        expect(me.id, sync.user?.id);
        expect(me.identifier, session.user?.identifier);
        debugPrint(
          'LIVE_GOOGLE: PASS real Google authentication, server token verification, SQL customer profile and SportMatch API session.',
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        session.logout();
        await session.googleLogin?.signOut();
        session.dispose();
      }
    },
    skip: !const bool.fromEnvironment('LIVE_GOOGLE_LOGIN'),
    timeout: const Timeout(Duration(minutes: 9)),
  );
}
