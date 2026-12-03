import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../firebase_options.dart';
import 'auth_service.dart';
import 'rest_google_auth_service.dart';

String firebaseAuthErrorMessage(FirebaseAuthException error) {
  switch (error.code) {
    case 'email-already-in-use':
      return 'An account already exists for that email.';
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'weak-password':
      return 'Use a longer password (at least 8 characters).';
    case 'wrong-password':
    case 'invalid-credential':
    case 'user-not-found':
      return 'Email or password is incorrect.';
    case 'too-many-requests':
      return 'Too many attempts. Wait and try again.';
    case 'requires-recent-login':
      return 'Sign in again, then delete the account.';
    default:
      return error.message ?? 'Sign-in failed';
  }
}

/// Google sign-in via Firebase Auth.
///
/// Web (GitHub Pages) uses [FirebaseAuth.signInWithPopup]. Android uses the
/// web OAuth client in an in-app browser ([androidGoogleIdToken]), the same
/// path as 1.0.4. There is no `google-services.json`, so the native
/// Credential Manager plugin is not used on Android: it requires that web
/// client id as `serverClientId` and an Android OAuth client for the signing
/// certificate. Windows still uses the plugin, with that web client id.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    this.androidGoogleIdToken,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;

  /// Android Google ID token from the web OAuth client. When set, Android
  /// does not call the native Google Sign-In plugin.
  final GoogleIdTokenSource? androidGoogleIdToken;
  var _googleInitialized = false;

  @override
  bool get isAvailable => Firebase.apps.isNotEmpty;

  @override
  AuthUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AuthUser?> authStateChanges() =>
      _auth.authStateChanges().map(_map);

  @override
  Future<AuthUser> signInWithGoogle() async {
    if (!isAvailable) {
      throw StateError(
        'Online accounts are not configured. Add the Firebase web config to '
        'lib/firebase_options.dart.',
      );
    }

    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..setCustomParameters({'prompt': 'select_account'});

    final UserCredential cred;
    try {
      if (kIsWeb) {
        cred = await _auth.signInWithPopup(provider);
      } else if (defaultTargetPlatform == TargetPlatform.android &&
          androidGoogleIdToken != null) {
        cred = await _signInWithGoogleIdToken(await androidGoogleIdToken!.getIdToken());
      } else {
        cred = await _signInNative(provider);
      }
    } on SignInException {
      rethrow;
    } catch (e) {
      throw SignInException(signInErrorMessage(e));
    }

    final user = cred.user;
    if (user == null) {
      throw const SignInException('Google sign-in was cancelled');
    }
    return _map(user)!;
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw const SignInException('Could not create the account');
      }
      await user.sendEmailVerification();
      return _map(user)!;
    } on FirebaseAuthException catch (e) {
      throw SignInException(firebaseAuthErrorMessage(e));
    }
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw const SignInException('Could not sign in');
      }
      return _map(user)!;
    } on FirebaseAuthException catch (e) {
      throw SignInException(firebaseAuthErrorMessage(e));
    }
  }

  @override
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const SignInException('Not signed in');
    }
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw SignInException(firebaseAuthErrorMessage(e));
    }
  }

  @override
  Future<AuthUser> reloadUser() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const SignInException('Not signed in');
    }
    await user.reload();
    final fresh = _auth.currentUser;
    if (fresh == null) {
      throw const SignInException('Not signed in');
    }
    return _map(fresh)!;
  }

  @override
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const SignInException('Not signed in');
    }
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw SignInException(firebaseAuthErrorMessage(e));
    }
  }

  Future<UserCredential> _signInNative(GoogleAuthProvider provider) async {
    try {
      if (!_googleInitialized) {
        await _googleSignIn.initialize(
          serverClientId: DefaultFirebaseOptions.googleWebClientId,
        );
        _googleInitialized = true;
      }
      final account = await _googleSignIn.authenticate(
        scopeHint: const ['email'],
      );
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google sign-in did not return an ID token');
      }
      return await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on SignInException {
      rethrow;
    } catch (e) {
      if (defaultTargetPlatform == TargetPlatform.android) {
        throw SignInException(signInErrorMessage(e));
      }
      // Windows (and any host without the plugin) uses Firebase's provider flow.
      try {
        return await _auth.signInWithProvider(provider);
      } catch (fallback) {
        throw SignInException(
          '${signInErrorMessage(e)} (fallback: ${signInErrorMessage(fallback)})',
        );
      }
    }
  }

  Future<UserCredential> _signInWithGoogleIdToken(String idToken) async {
    try {
      return await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on FirebaseAuthException catch (e) {
      throw SignInException(
        'Google sign-in failed (${e.code}): ${e.message ?? firebaseAuthErrorMessage(e)}',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Plugin may be missing on Windows.
      }
    }
    await _auth.signOut();
  }

  static AuthUser? _map(User? user) {
    if (user == null) return null;
    final providers = [
      for (final provider in user.providerData)
        if (provider.providerId.isNotEmpty) provider.providerId,
    ];
    return AuthUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      emailVerified: user.emailVerified,
      providerIds: providers.isEmpty ? const ['google.com'] : providers,
    );
  }
}
