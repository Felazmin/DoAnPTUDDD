part of 'demo_session.dart';

extension GoogleSession on DemoSession {
  void restoreServerIdentity(OnlineUser value, int epoch) {
    if (_disposed ||
        bookingSync!.sessionEpoch != epoch ||
        bookingSync!.user != null) {
      return;
    }
    user = DemoUser(
      name: value.name,
      identifier: value.role == 'admin'
          ? '__admin__'
          : value.owner && value.identifier == DemoSession.ownerEmail
          ? '__owner__'
          : value.identifier,
      role: value.role == 'admin'
          ? DemoRole.admin
          : value.owner
          ? DemoRole.owner
          : DemoRole.player,
    );
    bookingSync!.restoreAccount(value, epoch);
    _changed();
  }

  void cancelGoogleLogin() {
    final sync = bookingSync, epoch = _googleEpoch;
    if (_googleBusy && sync != null && epoch == sync.sessionEpoch) {
      // Invalidate immediately; defer notifications if the route is being disposed.
      _googleEpoch = null;
      scheduleMicrotask(() {
        if (!_disposed && sync.sessionEpoch == epoch) {
          sync.clear();
          user = null;
          _activeEmployeeId = null;
          _changed();
        }
      });
    }
  }

  Future<T> withGoogleLinkAction<T>(
    Future<T> Function(GoogleLoginGateway) action, {
    GoogleLoginGateway? gatewayOverride,
  }) async {
    final gateway = gatewayOverride ?? googleLogin;
    if (gateway == null || !gateway.supported) {
      throw const OnlineFailure(
        'Liên kết Google hiện hỗ trợ trên ứng dụng Android.',
      );
    }
    if (_googleBusy) {
      throw const OnlineFailure('Đang có thao tác Google khác. Vui lòng chờ.');
    }
    if (bookingSync?.api.sessionGrant != null &&
        bookingSync?.api.sessionRenewer != null) {
      await bookingSync!.api.ensureSession();
      if (_googleBusy) {
        throw const OnlineFailure(
          'Đang có thao tác xác thực khác. Vui lòng chờ.',
        );
      }
    }
    _googleBusy = true;
    _googleEpoch = null;
    try {
      return await action(gateway);
    } finally {
      try {
        await gateway.signOut();
      } finally {
        _googleBusy = false;
        _googleEpoch = null;
      }
    }
  }

  bool get firebaseActionBusy => _googleBusy;
  bool get googleAvailable =>
      bookingSync != null && googleLogin?.supported == true;
  Future<bool> authenticateGoogle({
    String expectedRole = "customer",
    GoogleLoginGateway? gatewayOverride,
    required Future<GoogleProfileInput?> Function(GoogleLoginIdentity)
    completeProfile,
  }) async {
    _requireReady();
    final sync = bookingSync;
    final gateway = gatewayOverride ?? googleLogin;
    if (sync == null || gateway == null || !gateway.supported) {
      throw const OnlineFailure(
        'Đăng nhập Google chưa khả dụng trên thiết bị này.',
      );
    }
    if (_googleBusy) {
      throw const OnlineFailure('Đang xử lý đăng nhập Google. Vui lòng chờ.');
    }
    _googleBusy = true;
    sync.clear();
    user = null;
    _activeEmployeeId = null;
    _changed();
    final epoch = sync.sessionEpoch;
    _googleEpoch = epoch;
    bool current() =>
        !_disposed && sync.sessionEpoch == epoch && _googleEpoch == epoch;
    void guard() {
      if (!current()) {
        throw const OnlineFailure(
          'Phiên đăng nhập đã thay đổi. Vui lòng thử lại.',
        );
      }
    }

    bool committed = false;
    try {
      final config = await sync.api.firebaseConfig();
      guard();
      if (config['enabled'] != true || config['projectId'] is! String) {
        throw const OnlineFailure(
          'Đăng nhập Google hiện chưa sẵn sàng. Vui lòng thử lại sau.',
        );
      }
      final identity = await gateway.signIn(config['projectId'] as String);
      guard();
      if (identity == null) {
        return false;
      }
      OnlineUser result;
      try {
        result = await sync.signInFirebase(
          identity.token,
          expectedRole: expectedRole,
        );
      } on OnlineFailure catch (e) {
        guard();
        if (e.code != 'profile_required') rethrow;
        if (expectedRole != 'customer') {
          throw const OnlineFailure(
            'Google chưa được liên kết với tài khoản của vai trò này. Hãy đăng nhập bằng mật khẩu và mở Bảo mật tài khoản để liên kết.',
          );
        }
        final profile = await completeProfile(identity);
        guard();
        if (profile == null) {
          return false;
        }
        result = await sync.signInFirebase(identity.token, profile: profile);
      }
      guard();
      user = DemoUser(
        name: result.name,
        identifier: result.role == 'admin'
            ? '__admin__'
            : result.owner && result.identifier == DemoSession.ownerEmail
            ? '__owner__'
            : result.identifier,
        role: result.role == 'admin'
            ? DemoRole.admin
            : result.owner
            ? DemoRole.owner
            : DemoRole.player,
        registeredAt: result.registeredAt,
      );
      _activeEmployeeId = null;
      _changed();
      await sync.refresh();
      guard();
      if (sync.user?.id != result.id) {
        throw const OnlineFailure(
          'Không xác nhận được phiên đăng nhập. Vui lòng thử lại.',
        );
      }
      committed = true;
      return true;
    } catch (_) {
      if (current()) {
        sync.clear();
        user = null;
        _activeEmployeeId = null;
        _changed();
      }
      rethrow;
    } finally {
      if (!committed) {
        await gateway.signOut();
      }
      _googleBusy = false;
      _googleEpoch = null;
    }
  }
}
