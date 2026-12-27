import 'package:flutter/foundation.dart';

import 'play_store_listing.dart';
import 'rating_prompt_policy.dart';
import 'rating_prompt_store.dart';

/// Local reminder state for Rate & Feedback. Never uploaded.
class RatingPromptController extends ChangeNotifier {
  RatingPromptController({
    RatingPromptStore? store,
    PlayStoreListing? listing,
    DateTime Function()? clock,
    this._promptOnThisPlatform,
  }) : _store = store ?? RatingPromptStore(),
       _listing = listing ?? PlayStoreListing(),
       _clock = clock ?? DateTime.now;

  final RatingPromptStore _store;
  final PlayStoreListing _listing;
  final DateTime Function() _clock;
  final bool? _promptOnThisPlatform;

  var _launchRecorded = false;
  var presenting = false;

  bool get promptOnThisPlatform =>
      _promptOnThisPlatform ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  PlayStoreListing get listing => _listing;

  Future<void> recordLaunchIfNeeded() async {
    if (_launchRecorded) return;
    _launchRecorded = true;
    await _store.incrementSessionCount();
  }

  Future<bool> shouldPresent({
    required int savedTransactionCount,
    required bool tourVisible,
  }) async {
    if (!promptOnThisPlatform || tourVisible || presenting) return false;
    final state = await _store.load();
    return RatingPromptPolicy.shouldShow(
      state: state,
      savedTransactionCount: savedTransactionCount,
      now: _clock(),
    );
  }

  Future<void> markLater() async {
    await _store.markLater(
      _clock().toUtc().add(RatingPromptPolicy.laterCooldown),
    );
    notifyListeners();
  }

  Future<void> markNeverAsk() async {
    await _store.markNeverAsk();
    notifyListeners();
  }

  Future<void> markOpenedStore() async {
    await _store.markOpenedStore();
    notifyListeners();
  }

  Future<bool> openListing() => _listing.open();
}
