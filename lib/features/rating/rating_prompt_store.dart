import 'package:shared_preferences/shared_preferences.dart';

/// Device-only rating prompt state. Not part of the ledger snapshot.
class RatingPromptState {
  const RatingPromptState({
    this.sessionCount = 0,
    this.neverAsk = false,
    this.openedStore = false,
    this.laterUntil,
  });

  final int sessionCount;
  final bool neverAsk;
  final bool openedStore;
  final DateTime? laterUntil;

  bool get completed => neverAsk || openedStore;
}

class RatingPromptStore {
  static const sessionCountKey = 'zentho_rating_session_count_v1';
  static const neverAskKey = 'zentho_rating_never_ask_v1';
  static const openedStoreKey = 'zentho_rating_opened_store_v1';
  static const laterUntilKey = 'zentho_rating_later_until_v1';

  Future<RatingPromptState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final laterRaw = prefs.getString(laterUntilKey);
    return RatingPromptState(
      sessionCount: prefs.getInt(sessionCountKey) ?? 0,
      neverAsk: prefs.getBool(neverAskKey) ?? false,
      openedStore: prefs.getBool(openedStoreKey) ?? false,
      laterUntil: laterRaw == null ? null : DateTime.tryParse(laterRaw),
    );
  }

  Future<int> incrementSessionCount() async {
    final prefs = await SharedPreferences.getInstance();
    final next = (prefs.getInt(sessionCountKey) ?? 0) + 1;
    await prefs.setInt(sessionCountKey, next);
    return next;
  }

  Future<void> markLater(DateTime until) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(laterUntilKey, until.toUtc().toIso8601String());
  }

  Future<void> markNeverAsk() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(neverAskKey, true);
    await prefs.remove(laterUntilKey);
  }

  Future<void> markOpenedStore() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(openedStoreKey, true);
    await prefs.remove(laterUntilKey);
  }
}
