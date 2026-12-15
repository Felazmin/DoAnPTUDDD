import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../online/online_api.dart';
import 'google_login_gateway.dart';

// Uses the same verified-token exchange and SQL session safeguards as Google.
class FirebaseEmailGateway implements GoogleLoginGateway {
  FirebaseEmailGateway(
    this.email,
    this.password, {
    this.register = false,
    this.linkGoogle,
    this.isCurrent,
  });
  final String email, password;
  final bool register;
  final GoogleLoginGateway? linkGoogle;
  final bool Function()? isCurrent;
  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  Future<FirebaseAuth> auth(String projectId) async {
    if (!supported) {
      throw const OnlineFailure('Email Firebase hiện hỗ trợ Android.');
    }
    final app = await Firebase.initializeApp();
    if (app.options.projectId != projectId) {
      throw const OnlineFailure('Dự án Firebase chưa khớp máy chủ.');
    }
    return FirebaseAuth.instance;
  }

  static OnlineFailure failure(FirebaseAuthException e) =>
      OnlineFailure(switch (e.code) {
        'email-already-in-use' =>
          'Email đã có trên Firebase. Hãy đăng nhập hoặc đặt lại mật khẩu.',
        'weak-password' => 'Mật khẩu chưa đạt yêu cầu bảo mật của Firebase.',
        'too-many-requests' => 'Thao tác quá nhiều lần. Vui lòng thử lại sau.',
        'network-request-failed' =>
          'Không kết nối được Firebase. Kiểm tra mạng rồi thử lại.',
        'operation-not-allowed' => 'Máy chủ Firebase chưa bật Email/Password.',
        _ => 'Không xác thực được email và mật khẩu. Vui lòng kiểm tra lại.',
      }, code: e.code);
  @override
  Future<GoogleLoginIdentity?> signIn(String projectId) async {
    final a = await auth(projectId);
    try {
      UserCredential result;
      if (linkGoogle != null) {
        final google = await linkGoogle!.signIn(projectId);
        if (isCurrent?.call() == false || google == null) {
          throw const OnlineFailure('Đã hủy liên kết.');
        }
        final original = a.currentUser;
        if (original == null ||
            original.uid != google.uid ||
            original.email?.toLowerCase() != email.toLowerCase()) {
          throw const OnlineFailure(
            'Cần chọn đúng Google và email đã liên kết.',
          );
        }
        final credential = EmailAuthProvider.credential(
          email: email,
          password: password,
        );
        if (!original.providerData.any((p) => p.providerId == 'password')) {
          await original.linkWithCredential(credential);
        }
        if (isCurrent?.call() == false) {
          throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
        }
        result = await original.reauthenticateWithCredential(credential);
      } else {
        await a.signOut();
        result = register
            ? await a.createUserWithEmailAndPassword(
                email: email,
                password: password,
              )
            : await a.signInWithEmailAndPassword(
                email: email,
                password: password,
              );
      }
      final user = result.user!;
      if (!user.emailVerified) {
        await user.sendEmailVerification();
        throw const OnlineFailure(
          'Đã gửi email xác minh. Mở hộp thư (kiểm tra cả Spam), bấm liên kết rồi quay lại đăng nhập. Chưa tạo hồ sơ SportMatch khi email chưa xác minh.',
          code: 'email_unverified',
        );
      }
      final token = await user.getIdToken(true);
      if (token == null) {
        throw const OnlineFailure('Chưa nhận được phiên Firebase.');
      }
      return GoogleLoginIdentity(
        token: token,
        uid: user.uid,
        email: user.email!,
        name: user.displayName ?? '',
      );
    } on FirebaseAuthException catch (e) {
      throw failure(e);
    }
  }

  Future<void> reset(String projectId) async {
    try {
      final a = await auth(projectId);
      await a.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // Keep the result identical for unknown and known addresses.
      if (e.code != 'user-not-found' && e.code != 'invalid-credential') {
        throw failure(e);
      }
    }
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isNotEmpty) await FirebaseAuth.instance.signOut();
  }
}
