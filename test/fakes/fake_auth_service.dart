import 'dart:async';

import 'package:zentho/data/auth/auth_service.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({
    this.uid = 'user-1',
    this.email = 'ada@example.com',
    this.displayName = 'Ada',
    AuthUser? signedIn,
  }) : _user = signedIn;

  final String uid;
  final String email;
  final String displayName;

  AuthUser? _user;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() => _controller.stream;

  bool emailVerifiedOnSignIn = true;

  @override
  Future<AuthUser> signInWithGoogle() async {
    _user = AuthUser(uid: uid, email: email, displayName: displayName);
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUser(
      uid: uid,
      email: email,
      displayName: displayName,
      emailVerified: false,
      providerIds: const ['password'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _user = AuthUser(
      uid: uid,
      email: email,
      displayName: displayName,
      emailVerified: emailVerifiedOnSignIn,
      providerIds: const ['password'],
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<AuthUser> reloadUser() async {
    final current = _user;
    if (current == null) {
      throw StateError('Not signed in');
    }
    _user = AuthUser(
      uid: current.uid,
      email: current.email,
      displayName: current.displayName,
      emailVerified: true,
      providerIds: current.providerIds,
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> deleteAccount() async {
    _user = null;
    _controller.add(null);
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }
}
