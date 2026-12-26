import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zentho/features/rating/play_store_listing.dart';
import 'package:zentho/features/rating/rating_copy.dart';
import 'package:zentho/features/rating/rating_prompt_policy.dart';
import 'package:zentho/features/rating/rating_prompt_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('meaningful usage is three sessions or three saved transactions', () {
    expect(
      RatingPromptPolicy.hasMeaningfulUsage(
        sessionCount: 2,
        savedTransactionCount: 2,
      ),
      isFalse,
    );
    expect(
      RatingPromptPolicy.hasMeaningfulUsage(
        sessionCount: 3,
        savedTransactionCount: 0,
      ),
      isTrue,
    );
    expect(
      RatingPromptPolicy.hasMeaningfulUsage(
        sessionCount: 1,
        savedTransactionCount: 3,
      ),
      isTrue,
    );
  });

  test(
    'prompt stays hidden until usage, after Later, and after completion',
    () {
      final now = DateTime.utc(2026, 12, 26, 12);
      expect(
        RatingPromptPolicy.shouldShow(
          state: const RatingPromptState(sessionCount: 2),
          savedTransactionCount: 1,
          now: now,
        ),
        isFalse,
      );
      expect(
        RatingPromptPolicy.shouldShow(
          state: const RatingPromptState(sessionCount: 3),
          savedTransactionCount: 0,
          now: now,
        ),
        isTrue,
      );
      expect(
        RatingPromptPolicy.shouldShow(
          state: RatingPromptState(
            sessionCount: 4,
            laterUntil: now.add(const Duration(days: 1)),
          ),
          savedTransactionCount: 0,
          now: now,
        ),
        isFalse,
      );
      expect(
        RatingPromptPolicy.shouldShow(
          state: RatingPromptState(
            sessionCount: 4,
            laterUntil: now.subtract(const Duration(minutes: 1)),
          ),
          savedTransactionCount: 0,
          now: now,
        ),
        isTrue,
      );
      expect(
        RatingPromptPolicy.shouldShow(
          state: const RatingPromptState(sessionCount: 4, neverAsk: true),
          savedTransactionCount: 9,
          now: now,
        ),
        isFalse,
      );
      expect(
        RatingPromptPolicy.shouldShow(
          state: const RatingPromptState(sessionCount: 4, openedStore: true),
          savedTransactionCount: 9,
          now: now,
        ),
        isFalse,
      );
    },
  );

  test('Later, No thanks, and opening the store persist locally', () async {
    SharedPreferences.setMockInitialValues({});
    final store = RatingPromptStore();
    expect((await store.load()).sessionCount, 0);

    expect(await store.incrementSessionCount(), 1);
    expect(await store.incrementSessionCount(), 2);
    expect((await store.load()).sessionCount, 2);

    final until = DateTime.utc(2027, 1, 2, 8);
    await store.markLater(until);
    expect((await store.load()).laterUntil, until);

    await store.markNeverAsk();
    final afterNever = await store.load();
    expect(afterNever.neverAsk, isTrue);
    expect(afterNever.laterUntil, isNull);
    expect(afterNever.completed, isTrue);

    SharedPreferences.setMockInitialValues({});
    await store.markOpenedStore();
    final afterOpen = await store.load();
    expect(afterOpen.openedStore, isTrue);
    expect(afterOpen.completed, isTrue);
  });

  test('Android tries the market listing, then the https fallback', () async {
    final launched = <Uri>[];
    final listing = PlayStoreListing(
      isWeb: false,
      platform: TargetPlatform.android,
      canLaunch: (uri) async => uri.scheme == 'market',
      launch: (uri, {mode = LaunchMode.platformDefault}) async {
        launched.add(uri);
        return uri.scheme == 'https';
      },
    );

    expect(await listing.open(), isTrue);
    expect(launched, [PlayStoreListing.marketUri, PlayStoreListing.httpsUri]);
  });

  test('Android opens the market listing when Play Store handles it', () async {
    final launched = <Uri>[];
    final listing = PlayStoreListing(
      isWeb: false,
      platform: TargetPlatform.android,
      canLaunch: (uri) async => true,
      launch: (uri, {mode = LaunchMode.platformDefault}) async {
        launched.add(uri);
        return true;
      },
    );

    expect(await listing.open(), isTrue);
    expect(launched, [PlayStoreListing.marketUri]);
  });

  test('web opens the https Play listing', () async {
    final launched = <Uri>[];
    LaunchMode? usedMode;
    final listing = PlayStoreListing(
      isWeb: true,
      platform: TargetPlatform.android,
      canLaunch: (uri) async => true,
      launch: (uri, {mode = LaunchMode.platformDefault}) async {
        launched.add(uri);
        usedMode = mode;
        return true;
      },
    );

    expect(await listing.open(), isTrue);
    expect(launched, [PlayStoreListing.httpsUri]);
    expect(usedMode, LaunchMode.platformDefault);
    expect(
      PlayStoreListing.httpsUri.toString(),
      'https://play.google.com/store/apps/details?id=com.zentho.zentho',
    );
    expect(
      PlayStoreListing.marketUri.toString(),
      'market://details?id=com.zentho.zentho',
    );
  });

  test('rating copy stays neutral and does not suggest a star rating', () {
    const phrases = [
      RatingCopy.settingsTitle,
      RatingCopy.settingsSubtitle,
      RatingCopy.dialogTitle,
      RatingCopy.dialogBody,
      RatingCopy.openStore,
      RatingCopy.later,
      RatingCopy.noThanks,
    ];
    final joined = phrases.join(' ').toLowerCase();
    expect(joined.contains('5-star'), isFalse);
    expect(joined.contains('5 star'), isFalse);
    expect(joined.contains('five star'), isFalse);
    expect(joined.contains('do you like'), isFalse);
    expect(joined.contains('enjoying'), isFalse);
    expect(RatingCopy.dialogBody.toLowerCase(), contains('honest feedback'));
    expect(RatingCopy.settingsTitle, 'Rate & Feedback');
  });
}
