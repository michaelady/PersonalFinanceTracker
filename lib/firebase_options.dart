// ============================================================
// ZENTHO FIREBASE CONFIG — this is the file to fill in.
//
// Until [apiKey], [appId], and [projectId] below are real values
// (not empty and not YOUR_* / FILL_IN placeholders), the app stays
// in local-only mode: no sign-in and no cloud upload.
//
// Put only the public client SDK config here.
// Never commit a service-account JSON, admin SDK key, or Play keystore.
// The web apiKey is not an admin secret; it ships inside the app.
// Analytics stays off (no measurementId).
//
// Web App Check uses Fraud Defense (reCAPTCHA Enterprise), not reCAPTCHA v3.
// The site key still lives in [recaptchaV3SiteKey]. Play Integrity is not
// registered yet: [playIntegrityRegistered] stays false so Android does not
// ask for an App Check token. Enforcement in the console stays off.
// Setup steps: docs/firebase-deploy.md
// ============================================================

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

abstract final class DefaultFirebaseOptions {
  /// True once [web] has a real apiKey, appId, and projectId.
  static bool get isConfigured =>
      _filled(web.apiKey) && _filled(web.appId) && _filled(web.projectId);

  /// Site key for App Check Fraud Defense (reCAPTCHA Enterprise) on the web
  /// app. The plain reCAPTCHA v3 provider is deprecated and is not used.
  /// Empty disables web App Check so the app still runs before the key exists.
  static const String recaptchaV3SiteKey =
      '6Lfa6T0uAAAAAAv0fBbRGXjCGuYTITWwOp0fVs1B';

  /// Android app id (`1:…:android:…`) for package `com.zentho.zentho`.
  /// Empty keeps the Identity Toolkit path.
  static const String androidAppId =
      '1:1086631824200:android:db83e83a1a4a330153c17d';

  /// Android API key from the Android app's client config.
  /// Public client key, same rule as [web.apiKey].
  static const String androidApiKey = 'AIzaSyCbXPyWAnBmTlX_ky3hH8S_dlnuqCTTYDU';

  /// Play Integrity is not registered for this Android app yet.
  /// While false, release builds do not activate Play Integrity and a missing
  /// App Check token does not block sign-in or Firestore. Console enforcement
  /// stays off either way.
  static const bool playIntegrityRegistered = false;

  static bool get isAndroidConfigured =>
      isConfigured && _filled(androidAppId) && _filled(androidApiKey);

  static bool get isAppCheckConfigured =>
      isConfigured && _filled(recaptchaV3SiteKey);

  static bool _filled(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    final upper = trimmed.toUpperCase();
    return !upper.startsWith('YOUR_') &&
        !upper.contains('REPLACE_ME') &&
        !upper.contains('FILL_IN') &&
        upper != 'TODO';
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    // Native targets compile against the public web SDK config until
    // platform-specific FlutterFire apps are added. Google sign-in on web
    // (GitHub Pages) is the supported success path for this release.
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return isAndroidConfigured ? android : web;
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        return web;
    }
  }

  static FirebaseOptions get android => FirebaseOptions(
    apiKey: androidApiKey,
    appId: androidAppId,
    messagingSenderId: web.messagingSenderId,
    projectId: web.projectId,
    storageBucket: web.storageBucket,
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCZel_O8VXFdC_wuJoDXH1nDAiUEel9lho',
    appId: '1:1086631824200:web:f93c573a3f71271053c17d',
    messagingSenderId: '1086631824200',
    projectId: 'zentho-db83e',
    authDomain: 'zentho-db83e.firebaseapp.com',
    storageBucket: 'zentho-db83e.firebasestorage.app',
  );

  /// OAuth Web client (`client_type` 3). Pass this as `serverClientId` to
  /// GoogleSignIn on Android. Do not pass [googleAndroidClientId] there.
  /// There is no google-services.json, so the plugin cannot discover it.
  static const String googleServerClientId =
      '1086631824200-a62ucca9e472i6okfd1d7dol59r96v9c.apps.googleusercontent.com';

  /// Same Web client. Kept so older call sites keep compiling.
  static const String googleWebClientId = googleServerClientId;

  /// Android OAuth client (`client_type` 1) for `com.zentho.zentho` and the
  /// upload-key SHA-1 only. Play App Signing uses a different certificate, so
  /// this client does not authorize installs from the Play Store. Not used as
  /// `serverClientId`. Add the App signing key SHA-1 in Firebase to create
  /// the matching client. Do not replace this id.
  static const String googleAndroidClientId =
      '1086631824200-ofcllmtsta2khgskt1fgne4mc0m46r2n.apps.googleusercontent.com';

  static const String authHandlerUrl =
      'https://zentho-db83e.firebaseapp.com/__/auth/handler';
}
