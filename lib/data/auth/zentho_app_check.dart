import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';

/// Activates Firebase App Check when the public config has the pieces it needs.
///
/// Web release: reCAPTCHA v3. Android release, after an Android app id is
/// filled in and Firebase is initialized with it: Play Integrity.
/// Debug builds use the App Check debug provider so a laptop can run without
/// Play, and print a token to register in the console.
///
/// A missing site key or Android app id leaves App Check off. Cloud calls
/// then work only while App Check enforcement is not turned on.
class ZenthoAppCheck {
  static bool active = false;

  static Future<void> activate() async {
    if (!DefaultFirebaseOptions.isConfigured) return;
    try {
      if (kIsWeb) {
        if (!DefaultFirebaseOptions.isAppCheckConfigured) return;
        final siteKey = DefaultFirebaseOptions.recaptchaV3SiteKey.trim();
        await FirebaseAppCheck.instance.activate(
          providerWeb: kDebugMode
              ? WebDebugProvider()
              : ReCaptchaV3Provider(siteKey),
        );
        active = true;
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.android &&
          DefaultFirebaseOptions.isAndroidConfigured) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? const AndroidDebugProvider()
              : const AndroidPlayIntegrityProvider(),
        );
        active = true;
      }
    } catch (e, st) {
      debugPrint('App Check was not activated: $e\n$st');
      active = false;
    }
  }

  static Future<String?> token() async {
    if (!active) return null;
    try {
      return await FirebaseAppCheck.instance.getToken();
    } catch (e) {
      debugPrint('App Check token unavailable: $e');
      return null;
    }
  }
}
