import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/data/auth/zentho_app_check.dart';
import 'package:zentho/firebase_options.dart';

void main() {
  test('public Firebase client config is filled for zentho-db83e', () {
    expect(DefaultFirebaseOptions.isConfigured, isTrue);
    expect(DefaultFirebaseOptions.web.projectId, 'zentho-db83e');
    expect(
      DefaultFirebaseOptions.androidAppId,
      '1:1086631824200:android:db83e83a1a4a330153c17d',
    );
    expect(
      DefaultFirebaseOptions.androidApiKey,
      'AIzaSyCbXPyWAnBmTlX_ky3hH8S_dlnuqCTTYDU',
    );
    expect(
      DefaultFirebaseOptions.recaptchaV3SiteKey,
      '6Lfa6T0uAAAAAAv0fBbRGXjCGuYTITWwOp0fVs1B',
    );
    expect(DefaultFirebaseOptions.isAndroidConfigured, isTrue);
    expect(DefaultFirebaseOptions.isAppCheckConfigured, isTrue);
  });

  test('web App Check uses reCAPTCHA Enterprise and Play Integrity stays off', () {
    final provider = ZenthoAppCheck.enterpriseWebProvider();
    expect(provider, isA<ReCaptchaEnterpriseProvider>());
    expect(provider, isNot(isA<ReCaptchaV3Provider>()));
    expect(
      (provider as ReCaptchaEnterpriseProvider).siteKey,
      DefaultFirebaseOptions.recaptchaV3SiteKey,
    );
    expect(DefaultFirebaseOptions.playIntegrityRegistered, isFalse);
    expect(ZenthoAppCheck.playIntegrityEnabled, isFalse);
  });

  test('missing App Check token does not throw', () async {
    ZenthoAppCheck.active = false;
    expect(await ZenthoAppCheck.token(), isNull);
  });
}
