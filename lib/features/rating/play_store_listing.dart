import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

typedef PlayStoreCanLaunch = Future<bool> Function(Uri uri);
typedef PlayStoreLaunch = Future<bool> Function(Uri uri, {LaunchMode mode});

/// Opens the Zentho Google Play listing.
///
/// Android tries `market://details?id=com.zentho.zentho` first, then the
/// https listing. Web and other platforms open the https listing.
class PlayStoreListing {
  PlayStoreListing({
    PlayStoreCanLaunch? canLaunch,
    PlayStoreLaunch? launch,
    bool? isWeb,
    TargetPlatform? platform,
  }) : _canLaunch = canLaunch ?? canLaunchUrl,
       _launch = launch ?? _launchUrl,
       _isWeb = isWeb ?? kIsWeb,
       _platform = platform ?? defaultTargetPlatform;

  static const applicationId = 'com.zentho.zentho';

  static final Uri marketUri = Uri.parse('market://details?id=$applicationId');

  static final Uri httpsUri = Uri.parse(
    'https://play.google.com/store/apps/details?id=$applicationId',
  );

  final PlayStoreCanLaunch _canLaunch;
  final PlayStoreLaunch _launch;
  final bool _isWeb;
  final TargetPlatform _platform;

  static Future<bool> _launchUrl(
    Uri uri, {
    LaunchMode mode = LaunchMode.platformDefault,
  }) {
    return launchUrl(uri, mode: mode);
  }

  /// Opens the store listing. Returns whether a launch succeeded.
  Future<bool> open() async {
    if (!_isWeb && _platform == TargetPlatform.android) {
      try {
        if (await _canLaunch(marketUri)) {
          final openedMarket = await _launch(
            marketUri,
            mode: LaunchMode.externalApplication,
          );
          if (openedMarket) return true;
        }
      } catch (_) {
        // Fall through to the https listing.
      }
    }

    final mode = _isWeb
        ? LaunchMode.platformDefault
        : LaunchMode.externalApplication;
    try {
      return await _launch(httpsUri, mode: mode);
    } catch (_) {
      return false;
    }
  }
}
