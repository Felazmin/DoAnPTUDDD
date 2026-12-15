part of 'online_api.dart';

extension FirebaseLoginApi on OnlineApi {
  Future<void> refreshDeviceSession(
    Map<String, dynamic> grant, {
    String? idToken,
  }) async {
    final generation = _authGeneration;
    final result = Map<String, dynamic>.from(
      await _request('POST', 'api/auth/session/refresh', {
        'refreshToken': grant['refreshToken'],
        'idToken': idToken,
      }, false) as Map,
    );
    if (generation != _authGeneration || _closed) {
      throw const OnlineFailure('Phiên tài khoản đã thay đổi.');
    }
    if (result['userId'] != grant['userId'] ||
        result['role'] != grant['role'] ||
        result['firebaseUid'] != grant['firebaseUid']) {
      throw const OnlineFailure(
        'Thông tin phiên không khớp.',
        status: 401,
        code: 'session_expired',
      );
    }
    installSession(result);
  }

  Future<void> revokeDeviceSession(Map<String, dynamic> grant) async {
    await _request('POST', 'api/auth/session/logout', {
      'refreshToken': grant['refreshToken'],
    }, false);
  }

  Future<void> logoutAllDevices() async {
    await _request('POST', 'api/auth/session/logout-all', {});
  }

  Future<Map<String, dynamic>> googleLinkStatus({bool email = false}) async =>
      Map<String, dynamic>.from(
        await _request(
          'GET',
          email
              ? 'api/auth/firebase/link?provider=password'
              : 'api/auth/firebase/link',
        ) as Map,
      );
  Future<Map<String, dynamic>> authorizeGoogleLink(
    String password, {
    bool email = false,
  }) async => Map<String, dynamic>.from(
    await _request('POST', 'api/auth/firebase/link/authorize', {
      'currentPassword': password,
      if (email) 'provider': 'password',
    }) as Map,
  );
  Future<Map<String, dynamic>> linkGoogle(Map<String, Object?> input) async =>
      Map<String, dynamic>.from(
        await _request('POST', 'api/auth/firebase/link', input) as Map,
      );
  Future<Map<String, dynamic>> firebaseConfig() async =>
      Map<String, dynamic>.from(
        await _request('GET', 'api/auth/firebase/config') as Map,
      );
  Future<OnlineUser> loginFirebase(
    String idToken, {
    GoogleProfileInput? profile,
  }) async {
    logout();
    final generation = _authGeneration;
    final result = await _request('POST', 'api/auth/firebase', {
      'idToken': idToken,
      'consent': profile?.consent ?? false,
      if (profile != null) 'name': profile.name,
      if (profile != null) 'phone': profile.phone,
    }) as Map;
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
}
