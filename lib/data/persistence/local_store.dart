import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/models.dart';

/// Offline-first JSON persistence via SharedPreferences (works on Android, Windows, Web).
class LocalStore {
  static const _prefsKey = 'zentho_finance_snapshot_v1';
  static const _updatedAtKey = 'zentho_finance_snapshot_updated_at_v1';

  /// Extra-password envelope. Presence means the feature stays on even if
  /// the preference flag was never written.
  static const sealedSnapshotKey = 'zentho_finance_snapshot_sealed_v1';
  static const extraPasswordEnabledKey = 'zentho_extra_password_enabled_v1';
  /// v3 stores a real 1Y daily series (v2 compact ~100 bars was labeled `1y`).
  static const _quotesKey = 'zentho_quote_cache_v3';
  static const _finnhubKey = 'zentho_finnhub_token_v1';
  static const _alphaVantageKey = 'zentho_alphavantage_token_v1';
  static const _twelveDataKey = 'zentho_twelvedata_token_v1';

  /// Device-only. Not part of [FinanceSnapshot], so it is never uploaded.
  static const walkthroughSeenKey = 'zentho_walkthrough_seen_v1';
  static const walkthroughPendingKey = 'zentho_walkthrough_pending_v1';

  Future<FinanceSnapshot?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return null;
      return FinanceSnapshot.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> loadSealed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(sealedSnapshotKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // A corrupt seal must not look like "no ledger". Callers treat a
      // thrown load as locked data, not as a fresh install.
      rethrow;
    }
  }

  Future<void> saveSealed(Map<String, dynamic> sealed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(sealedSnapshotKey, jsonEncode(sealed));
  }

  Future<void> clearSealed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(sealedSnapshotKey);
  }

  /// Removes the plaintext snapshot after a verified seal exists.
  Future<void> removePlaintextSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove(_updatedAtKey);
  }

  Future<bool> extraPasswordEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(extraPasswordEnabledKey) ?? false;
  }

  Future<void> setExtraPasswordEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(extraPasswordEnabledKey, enabled);
  }

  Future<void> save(FinanceSnapshot snapshot, {DateTime? updatedAt}) async {
    final raw = jsonEncode(snapshot.toJson());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, raw);
    if (updatedAt != null) {
      await prefs.setString(
        _updatedAtKey,
        updatedAt.toUtc().toIso8601String(),
      );
    }
  }

  Future<DateTime?> loadUpdatedAt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_updatedAtKey);
      if (raw == null || raw.isEmpty) return null;
      return DateTime.tryParse(raw)?.toUtc();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, CachedQuote>> loadQuotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('zentho_quote_cache_v1');
      var raw = prefs.getString(_quotesKey);
      var fromLegacy = false;
      if (raw == null) {
        raw = prefs.getString('zentho_quote_cache_v2');
        fromLegacy = raw != null;
      }
      if (raw == null) return {};
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in json.entries)
          e.key.toUpperCase(): _quoteFromCacheJson(
            e.value as Map<String, dynamic>,
            fromLegacy: fromLegacy,
          ),
      };
    } catch (_) {
      return {};
    }
  }

  CachedQuote _quoteFromCacheJson(
    Map<String, dynamic> json, {
    required bool fromLegacy,
  }) {
    final quote = CachedQuote.fromJson(json);
    if (!fromLegacy) return quote;
    // v2 labeled compact ~100-day series as 1y. Keep last price, force a
    // one-time year backfill on the next refresh.
    return quote.copyWith(
      fetchedAt: DateTime.utc(2000),
      historyFetchedAt: const {},
    );
  }

  Future<void> saveQuotes(Map<String, CachedQuote> quotes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _quotesKey,
      jsonEncode({
        for (final e in quotes.entries) e.key.toUpperCase(): e.value.toJson(),
      }),
    );
  }

  Future<String?> loadFinnhubToken() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_finnhubKey)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  Future<void> saveFinnhubToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = token?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_finnhubKey);
    } else {
      await prefs.setString(_finnhubKey, trimmed);
    }
  }

  Future<String?> loadAlphaVantageToken() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_alphaVantageKey)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  Future<void> saveAlphaVantageToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = token?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_alphaVantageKey);
    } else {
      await prefs.setString(_alphaVantageKey, trimmed);
    }
  }

  Future<String?> loadTwelveDataToken() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_twelveDataKey)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  Future<void> saveTwelveDataToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = token?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_twelveDataKey);
    } else {
      await prefs.setString(_twelveDataKey, trimmed);
    }
  }

  Future<bool> walkthroughSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(walkthroughSeenKey) ?? false;
  }

  Future<bool> walkthroughPending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(walkthroughPendingKey) ?? false;
  }

  /// First entry into the app after setup. Clears any previous "seen" mark.
  Future<void> markWalkthroughPending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(walkthroughPendingKey, true);
    await prefs.setBool(walkthroughSeenKey, false);
  }

  /// Skip, Done, and the upgrade path. The tour stays dismissed until Replay.
  Future<void> markWalkthroughSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(walkthroughSeenKey, true);
    await prefs.setBool(walkthroughPendingKey, false);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove(_updatedAtKey);
    await prefs.remove(sealedSnapshotKey);
    await prefs.remove(extraPasswordEnabledKey);
    await prefs.remove(_quotesKey);
    await prefs.remove('zentho_quote_cache_v1');
    await prefs.remove(_finnhubKey);
    await prefs.remove(_alphaVantageKey);
    await prefs.remove(_twelveDataKey);
    await prefs.remove(walkthroughSeenKey);
    await prefs.remove(walkthroughPendingKey);
  }
}
