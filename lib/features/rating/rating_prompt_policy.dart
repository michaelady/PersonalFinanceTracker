import 'rating_prompt_store.dart';

/// When the Android rating reminder may appear.
abstract final class RatingPromptPolicy {
  static const minSessions = 3;
  static const minSavedTransactions = 3;
  static const laterCooldown = Duration(days: 7);

  static bool hasMeaningfulUsage({
    required int sessionCount,
    required int savedTransactionCount,
  }) {
    return sessionCount >= minSessions ||
        savedTransactionCount >= minSavedTransactions;
  }

  static bool shouldShow({
    required RatingPromptState state,
    required int savedTransactionCount,
    required DateTime now,
  }) {
    if (state.completed) return false;
    final laterUntil = state.laterUntil;
    if (laterUntil != null && now.toUtc().isBefore(laterUntil.toUtc())) {
      return false;
    }
    return hasMeaningfulUsage(
      sessionCount: state.sessionCount,
      savedTransactionCount: savedTransactionCount,
    );
  }
}
