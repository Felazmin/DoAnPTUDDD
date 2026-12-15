class GoogleLoginIdentity {
  const GoogleLoginIdentity({
    required this.token,
    required this.uid,
    required this.name,
    required this.email,
  });
  final String token, uid, name, email;
}

class GoogleProfileInput {
  const GoogleProfileInput({
    required this.name,
    required this.phone,
    required this.consent,
  });
  final String name, phone;
  final bool consent;
}

abstract interface class GoogleLoginGateway {
  bool get supported;
  Future<GoogleLoginIdentity?> signIn(String projectId);
  Future<void> signOut();
}
