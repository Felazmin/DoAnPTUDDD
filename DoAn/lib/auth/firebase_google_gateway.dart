import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../online/online_api.dart';
import 'google_login_gateway.dart';

class FirebaseGoogleGateway implements GoogleLoginGateway {
  Future<void>? _initializing;
  bool _initialized = false;
  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  Future<void> _initialize() async {
    try {
      await (_initializing ??= GoogleSignIn.instance.initialize());
      _initialized = true;
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  @override
  Future<GoogleLoginIdentity?> signIn(String projectId) async {
    if (!supported) {
      throw const OnlineFailure(
        'Đăng nhập Google hiện hỗ trợ trên ứng dụng Android.',
      );
    }
    try {
      final app = await Firebase.initializeApp();
      if (app.options.projectId != projectId) {
        throw const OnlineFailure(
          'Cấu hình đăng nhập Google của ứng dụng chưa khớp với máy chủ.',
        );
      }
      await _initialize();
      // A user action starts the account picker; do not silently reuse another account.
      await signOut();
      final google = await GoogleSignIn.instance.authenticate();
      final googleToken = google.authentication.idToken;
      if (googleToken == null) {
        throw const OnlineFailure(
          'Chưa nhận được thông tin xác thực Google. Vui lòng thử lại.',
        );
      }
      final result = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: googleToken),
      );
      final user = result.user;
      final token = await user?.getIdToken();
      if (user == null || token == null) {
        throw const OnlineFailure('Chưa xác minh được tài khoản Google.');
      }
      return GoogleLoginIdentity(
        token: token,
        uid: user.uid,
        name: user.displayName ?? google.displayName ?? '',
        email: user.email ?? google.email,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      throw const OnlineFailure(
        'Chưa đăng nhập được Google. Kiểm tra kết nối và cấu hình ứng dụng rồi thử lại.',
      );
    } on FirebaseAuthException catch (e) {
      throw OnlineFailure(
        e.code == 'account-exists-with-different-credential'
            ? 'Email đã được đăng ký bằng phương thức khác. Vui lòng dùng cách đăng nhập hiện có.'
            : e.code == 'network-request-failed'
            ? 'Không kết nối được dịch vụ Google. Vui lòng kiểm tra mạng.'
            : 'Không xác minh được tài khoản Google. Vui lòng thử lại.',
      );
    } on OnlineFailure {
      rethrow;
    } catch (_) {
      throw const OnlineFailure(
        'Đăng nhập Google chưa sẵn sàng. Vui lòng kiểm tra kết nối hoặc thử lại sau.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    if (_initialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
  }
}
