import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:zentho/data/auth/auth_service.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/legal/zentho_version.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/memory_user_cloud_store.dart';

void main() {
  test(
    'shown version is the pubspec versionName and hides the build number',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final raw = RegExp(
        r'^version:\s*(\S+)',
        multiLine: true,
      ).firstMatch(pubspec)!.group(1)!;
      final name = raw.split('+').first;
      expect(name, '1.0.10');
      expect(ZenthoVersion.display, name);
      expect(ZenthoVersion.display.contains('+'), isFalse);
      expect(ZenthoVersion.display.contains('18'), isFalse);
    },
  );

  test('sign-up rejects an empty email before contacting auth', () {
    final repo = FinanceRepository(
      auth: FakeAuthService(),
      userCloud: MemoryUserCloudStore(),
      refreshRatesOnInit: false,
    );
    expect(
      repo.signUpWithEmail(email: '   ', password: 'longpassword'),
      throwsA(
        isA<SignInException>().having(
          (e) => e.message,
          'message',
          'Enter a valid email address.',
        ),
      ),
    );
  });

  test('sign-in errors keep the underlying code', () {
    expect(
      signInErrorMessage(
        FirebaseAuthException(code: 'invalid-credential', message: 'bad token'),
      ),
      'invalid-credential: bad token',
    );
    expect(
      signInErrorMessage(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
          description: 'serverClientId must be provided',
        ),
      ),
      'GoogleSignIn:clientConfigurationError: serverClientId must be provided',
    );
    expect(
      signInErrorMessage(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[16] Account reauth failed.',
        ),
      ),
      'GoogleSignIn:canceled: [16] Account reauth failed.',
    );
    expect(
      signInErrorMessage(
        PlatformException(
          code: 'sign_in_failed',
          message: '10: DEVELOPER_ERROR',
        ),
      ),
      'sign_in_failed: 10: DEVELOPER_ERROR',
    );
  });

  test('Play reauth is not treated as the person cancelling', () {
    expect(
      googleSignInIsUserCancel(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[16] Account reauth failed.',
        ),
      ),
      isFalse,
    );
    expect(
      googleSignInIsUserCancel(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[16] Cancelled by user.',
        ),
      ),
      isTrue,
    );
    expect(
      googleSignInIsUserCancel(
        const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
      ),
      isTrue,
    );
    expect(
      googleSignInIsUserCancel(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: '[16] Account reauth failed.',
        ),
      ),
      isFalse,
    );
  });
}
