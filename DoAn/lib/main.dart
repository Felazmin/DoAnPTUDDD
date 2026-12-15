import 'auth/firebase_lifecycle.dart';
import 'auth/firebase_google_gateway.dart';
import 'push/push_sync.dart';
import 'push/push_device.dart';
import 'push/firebase_push_gateway.dart';
import 'push/push_views.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'online/communication_views.dart';

import 'package:flutter/foundation.dart';

import 'online/online_api.dart';
import 'online/booking_sync.dart';

import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'auth/demo_session.dart';
import 'auth/session_store.dart';
import 'venues/osm_venue_catalog.dart';
import 'demo/demo_seed_assets.dart';
import 'screens/home_navigation.dart';
import 'notifications/notification_center.dart';
import 'notifications/notification_store.dart';
import 'notifications/notification_scope.dart';
import 'notifications/reminder_gateway.dart';
import 'screens/notification_inbox_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppColors.green,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  const configuredApi = String.fromEnvironment('API_BASE_URL');
  final apiUrl = configuredApi.isNotEmpty
      ? configuredApi
      : kDebugMode
      ? defaultTargetPlatform == TargetPlatform.android
            ? 'http://10.0.2.2:5006'
            : 'http://localhost:5006'
      : '';
  final sync = apiUrl.isEmpty
      ? null
      : BookingSync(OnlineApi(baseUrl: apiUrl, allowInsecureHttp: kDebugMode));
  final session = DemoSession(
    bookingSync: sync,
    googleLogin: sync == null ? null : FirebaseGoogleGateway(),
    push: sync == null
        ? null
        : PushSync(
            sync,
            gateway: FirebasePushGateway(),
            store: SecurePushDeviceStore(),
          ),
    store: const SecureSessionStore(),
    venueCatalogLoader: loadOsmVenues,
    demoFixtureLoader: loadDemoSeedAssets,
  );
  runApp(
    MyApp(
      session: session,
      notificationCenter: NotificationCenter(
        session: session,
        store: NotificationStore(),
        gateway: LocalReminderGateway(),
      ),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.session, this.notificationCenter});
  final DemoSession? session;
  final NotificationCenter? notificationCenter;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _home = GlobalKey<HomeScreenState>();
  final _navigator = GlobalKey<NavigatorState>();
  DemoSession? get session => widget.session;
  Timer? _pushWaiter;
  FirebaseSessionLifecycle? _sessions;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (session?.bookingSync != null) {
      _sessions = FirebaseSessionLifecycle(
        session!,
        vault: SecureSessionVault(session!.bookingSync!.api.base.toString()),
        source: NativeFirebaseTokenSource(),
        releaseVault: SecureSessionVault(
          "${session!.bookingSync!.api.base}/pending-revocations",
        ),
      );
      unawaited(_sessions!.start());
    }
    session?.communication?.retain();
    session?.bookingSync?.realtime.retain();
    widget.notificationCenter?.onOpen = (notice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _navigator.currentContext;
        if (mounted && context != null && session != null) {
          unawaited(
            openBookingNotice(
              context,
              session!,
              widget.notificationCenter!,
              notice,
            ),
          );
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    };
    widget.notificationCenter?.start();
    unawaited(_startPush());
  }

  Future<void> _startPush() async {
    await widget.notificationCenter?.sync();
    if (!mounted) return;
    session?.push?.onOpen = _openPush;
    await session?.push?.start();
  }

  void _openPush(PushTap tap, bool waitedForLogin) {
    final sync = session?.bookingSync,
        actor = session?.bookingSync?.user?.id,
        epoch = session?.bookingSync?.sessionEpoch;
    _pushWaiter?.cancel();
    void attempt() {
      if (!mounted ||
          actor == null ||
          sync?.user?.id != actor ||
          sync?.sessionEpoch != epoch) {
        return;
      }
      final context = _navigator.currentContext;
      final homeContext = _home.currentContext;
      if (context == null ||
          waitedForLogin &&
              (homeContext == null ||
                  ModalRoute.of(homeContext)?.isCurrent != true)) {
        _pushWaiter = Timer(const Duration(milliseconds: 300), attempt);
        return;
      }
      unawaited(
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) =>
                ServerPushNoticeScreen(session: session!, id: tap.noticeId),
          ),
        ),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.notificationCenter?.sync();
  }

  @override
  void dispose() {
    _pushWaiter?.cancel();
    session?.push?.onOpen = null;
    session?.bookingSync?.realtime.release();
    session?.communication?.release();
    WidgetsBinding.instance.removeObserver(this);
    widget.notificationCenter?.onOpen = null;
    _sessions?.dispose();
    widget.notificationCenter?.dispose();
    super.dispose();
  }

  Widget _notifications(Widget child) => widget.notificationCenter == null
      ? child
      : NotificationScope(center: widget.notificationCenter!, child: child);

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigator,
    navigatorObservers: [communicationRoutes],
    debugShowCheckedModeBanner: false,
    title: 'NVH Sports',
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.green),
      textTheme: ThemeData.light().textTheme
          .merge(
            const TextTheme(
              displayLarge: TextStyle(letterSpacing: 0),
              displayMedium: TextStyle(letterSpacing: 0),
              displaySmall: TextStyle(letterSpacing: 0),
              headlineLarge: TextStyle(letterSpacing: 0),
              headlineMedium: TextStyle(letterSpacing: 0),
              headlineSmall: TextStyle(letterSpacing: 0),
              titleLarge: TextStyle(letterSpacing: 0),
              titleMedium: TextStyle(letterSpacing: 0),
              titleSmall: TextStyle(letterSpacing: 0),
              bodyLarge: TextStyle(letterSpacing: 0),
              bodyMedium: TextStyle(letterSpacing: 0),
              bodySmall: TextStyle(letterSpacing: 0),
              labelLarge: TextStyle(letterSpacing: 0),
              labelMedium: TextStyle(letterSpacing: 0),
              labelSmall: TextStyle(letterSpacing: 0),
            ),
          )
          .apply(
            fontFamily: 'Inter',
            bodyColor: AppColors.ink,
            displayColor: AppColors.ink,
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
    builder: (context, child) => _notifications(
      HomeNavigation(
        goHome: () => _home.currentState?.goHome(),
        goToTab: (index) => _home.currentState?.goToTab(index),
        child: session == null
            ? child!
            : ListenableBuilder(
                listenable: session!,
                builder: (context, _) => Column(
                  children: [
                    if (session!.saveFailed)
                      SafeArea(
                        bottom: false,
                        child: Material(
                          color: const Color(0xFFFFF3CD),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Chưa lưu được dữ liệu. Đừng đóng ứng dụng.',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                                TextButton(
                                  key: const Key('storage-retry-save'),
                                  onPressed: session!.retrySave,
                                  child: const Text('Thử lại'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Expanded(child: child!),
                  ],
                ),
              ),
      ),
    ),

    home: HomeScreen(key: _home, session: session),
  );
}
