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
// Leave [recaptchaV3SiteKey] empty until App Check is created.
// Leave the Android fields empty until an Android app is registered.
// Setup steps: docs/firebase-deploy.md
// ============================================================

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

abstract final class DefaultFirebaseOptions {
  /// True once [web] has a real apiKey, appId, and projectId.
  static bool get isConfigured =>
      _filled(web.apiKey) && _filled(web.appId) && _filled(web.projectId);

  /// reCAPTCHA v3 site key from Firebase App Check. Empty disables App Check
  /// so the app still runs before the key exists.
  static const String recaptchaV3SiteKey = '';

  /// Android app id (`1:…:android:…`). Empty keeps the Identity Toolkit path
  /// and does not turn on Play Integrity.
  static const String androidAppId = '';

  /// Android API key from the Android app's `google-services` client config.
  /// Public client key, same rule as [web.apiKey]. Leave empty until registered.
  static const String androidApiKey = '';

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

  /// Web OAuth client auto-created with Google sign-in. Used as
  /// `serverClientId` on Android and as the browser OAuth client when the
  /// native Google Sign-In plugin cannot run (no Android Firebase app / SHA-1).
  static const String googleWebClientId =
      '1086631824200-a62ucca9e472i6okfd1d7dol59r96v9c.apps.googleusercontent.com';

  static const String authHandlerUrl =
      'https://zentho-db83e.firebaseapp.com/__/auth/handler';
}
