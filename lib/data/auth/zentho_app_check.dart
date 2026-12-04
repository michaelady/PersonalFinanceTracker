import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// Activates Firebase App Check when the public config has a provider that
/// is actually registered.
///
/// Web uses Fraud Defense (reCAPTCHA Enterprise) with
/// [DefaultFirebaseOptions.recaptchaV3SiteKey]. The plain reCAPTCHA v3
/// provider is deprecated and its secret cannot be set in the console.
///
/// Android Play Integrity is not registered yet. [activate] does not call it
/// while [DefaultFirebaseOptions.playIntegrityRegistered] is false, and
/// [token] returns null if a token cannot be minted. Callers must keep
/// working with no token. App Check enforcement in the console stays off.
class ZenthoAppCheck {
  static bool active = false;

  /// Web provider for the registered App Check app. Null until a site key exists.
  static WebProvider? enterpriseWebProvider() {
    if (!DefaultFirebaseOptions.isAppCheckConfigured) return null;
    return ReCaptchaEnterpriseProvider(
      DefaultFirebaseOptions.recaptchaV3SiteKey.trim(),
    );
  }

  static bool get playIntegrityEnabled =>
      DefaultFirebaseOptions.playIntegrityRegistered &&
      DefaultFirebaseOptions.isAndroidConfigured;

  static Future<void> activate() async {
    if (!DefaultFirebaseOptions.isConfigured) return;
    try {
      if (kIsWeb) {
        final provider = enterpriseWebProvider();
        if (provider == null) return;
        await FirebaseAppCheck.instance.activate(providerWeb: provider);
        active = true;
        return;
      }
      if (defaultTargetPlatform != TargetPlatform.android ||
          !playIntegrityEnabled) {
        // No registered Android provider. Leave App Check off so requests
        // proceed without a token.
        active = false;
        return;
      }
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
      active = true;
    } catch (e, st) {
      debugPrint('App Check was not activated: $e\n$st');
      active = false;
    }
  }

  static Future<String?> token() async {
    if (!active) return null;
    try {
      final value = await FirebaseAppCheck.instance.getToken();
      if (value == null || value.isEmpty) return null;
      return value;
    } catch (e) {
      debugPrint('App Check token unavailable: $e');
      return null;
    }
  }
}
