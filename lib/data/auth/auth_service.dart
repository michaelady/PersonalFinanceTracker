import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Signed-in Firebase user. Household invite links are not identity.
class AuthUser {
  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.emailVerified = true,
    this.providerIds = const ['google.com'],
  });

  final String uid;
  final String? email;
  final String? displayName;
  final bool emailVerified;

  /// `google.com`, `password`, or both.
  final List<String> providerIds;

  /// Password accounts cannot sync until Firebase marks the email verified.
  /// Google accounts are treated as already verified.
  bool get needsEmailVerification =>
      providerIds.contains('password') && !emailVerified;

  /// Best label for Settings (email when present).
  String get label {
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return uid;
  }
}

/// Identity for personal ledger sync. Not used for household invite links.
abstract class AuthService {
  AuthUser? get currentUser;

  /// False when Firebase is not initialized (placeholders / tests).
  bool get isAvailable;

  Stream<AuthUser?> authStateChanges();

  Future<AuthUser> signInWithGoogle();

  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
  });

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> sendEmailVerification();

  /// Reloads [emailVerified] after the user taps the mail link.
  Future<AuthUser> reloadUser();

  /// Deletes the Firebase Auth user. Callers delete Firestore data first.
  Future<void> deleteAccount();

  Future<void> signOut();
}

/// User-facing Google / cloud sign-in failure. [toString] is the message
/// shown in the UI (no `Bad state:` prefix).
class SignInException implements Exception {
  const SignInException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// google_sign_in 7 uses [GoogleSignInExceptionCode.canceled] both when the
/// person closes the account sheet and when Credential Manager cannot
/// reauthenticate the Play-signed app (`[16] Account reauth failed`).
bool googleSignInIsUserCancel(GoogleSignInException error) {
  if (error.code != GoogleSignInExceptionCode.canceled) return false;
  final detail = (error.description ?? '').toLowerCase();
  if (detail.contains('reauth')) return false;
  return true;
}

/// Shown when native Google sign-in fails because the installed certificate
/// is not on the Android OAuth client, and the browser fallback also fails.
const String playAppSigningCertificateHint =
    'This Play install is signed by Google Play App Signing, not the upload '
    'key. In Firebase, open Project settings, Android app com.zentho.zentho, '
    'and add the App signing key certificate SHA-1 and SHA-256 from Play '
    'Console, Test and release, App integrity. Then try Sign in with Google '
    'again.';

String signInErrorMessage(Object error) {
  if (error is SignInException) return error.message;
  if (error is FirebaseAuthException) {
    final detail = error.message?.trim();
    if (detail == null || detail.isEmpty) return error.code;
    return '${error.code}: $detail';
  }
  if (error is GoogleSignInException) {
    final detail = error.description?.trim();
    final code = error.code.name;
    if (detail == null || detail.isEmpty) return 'GoogleSignIn:$code';
    return 'GoogleSignIn:$code: $detail';
  }
  if (error is PlatformException) {
    final detail = error.message?.trim();
    if (detail == null || detail.isEmpty) return error.code;
    return '${error.code}: $detail';
  }
  final raw = error.toString();
  for (final prefix in const ['Bad state: ', 'Exception: ']) {
    if (raw.startsWith(prefix)) return raw.substring(prefix.length);
  }
  return raw;
}

/// Default: unsigned-in, fully local. Used by tests and when Firebase is off.
class SignedOutAuthService implements AuthService {
  const SignedOutAuthService();

  @override
  AuthUser? get currentUser => null;

  @override
  bool get isAvailable => false;

  @override
  Stream<AuthUser?> authStateChanges() => const Stream.empty();

  @override
  Future<AuthUser> signInWithGoogle() => _unavailable();

  @override
  Future<AuthUser> signUpWithEmail({
    required String email,
    required String password,
  }) => _unavailable();

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) => _unavailable();

  @override
  Future<void> sendEmailVerification() => _unavailable();

  @override
  Future<AuthUser> reloadUser() => _unavailable();

  @override
  Future<void> deleteAccount() => _unavailable();

  Never _unavailable() {
    throw StateError(
      'Online accounts are not configured. Add the Firebase web config to '
      'lib/firebase_options.dart.',
    );
  }

  @override
  Future<void> signOut() async {}
}
