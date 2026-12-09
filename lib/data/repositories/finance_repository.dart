import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/models.dart';
import '../../domain/services/csv_data_exchange.dart';
import '../../domain/services/csv_import_service.dart';
import '../../domain/services/household_invite.dart';
import '../../domain/services/money_math.dart';
import '../../domain/services/month_cashflow.dart';
import '../../domain/services/portfolio_math.dart';
import '../../domain/services/supported_currencies.dart';
import '../../domain/services/yahoo_lots_csv.dart';
import '../auth/auth_service.dart';
import '../crypto/account_ledger_key.dart';
import '../crypto/household_seal.dart';
import '../crypto/ledger_vault.dart';
import '../crypto/local_ledger_seal.dart';
import '../crypto/vault_cipher.dart';
import '../crypto/vault_crypto.dart';
import '../persistence/encrypting_user_cloud_store.dart';
import '../persistence/firestore_household_cloud_store.dart';
import '../persistence/local_store.dart';
import '../persistence/user_cloud_store.dart';
import '../services/fx_rate_service.dart';
import '../services/household_cloud_store.dart';
import '../services/quote_client.dart';

class FinanceRepository extends ChangeNotifier {
  FinanceRepository({
    LocalStore? store,
    FxRateService? fxService,
    HouseholdCloudStore? householdCloud,
    QuoteClient? quoteClient,
    AuthService? auth,
    UserCloudStore? userCloud,
    LedgerVault? ledgerVault,
    HouseholdSealer? householdSealer,
    this.refreshRatesOnInit = true,
  })  : _store = store ?? LocalStore(),
        _fx = fxService ?? FxRateService(),
        _householdCloud = householdCloud ?? _defaultHouseholdCloud(),
        _injectedQuoteClient = quoteClient,
        _auth = auth ?? const SignedOutAuthService(),
        _userCloud = userCloud ?? const NoOpUserCloudStore(),
        _ledgerVault = ledgerVault, // ignore: prefer_initializing_formals
        _householdSealer = householdSealer ?? HouseholdSealer() {
    _authSub = _auth.authStateChanges().listen((_) {
      notifyListeners();
    });
  }

  static HouseholdCloudStore _defaultHouseholdCloud() {
    try {
      if (Firebase.apps.isNotEmpty) {
        return FirestoreHouseholdCloudStore();
      }
    } catch (_) {
      // Unit tests and hosts without a Firebase plugin.
    }
    return const UnavailableHouseholdCloudStore();
  }

  final LocalStore _store;
  final FxRateService _fx;
  final HouseholdCloudStore _householdCloud;
  final QuoteClient? _injectedQuoteClient;
  final AuthService _auth;
  final UserCloudStore _userCloud;
  final LedgerVault? _ledgerVault;
  final HouseholdSealer _householdSealer;
  final bool refreshRatesOnInit;
  final _uuid = const Uuid();
  static const _quotePause = Duration(milliseconds: 280);
  YahooQuoteClient? _yahooClient;
  CompositeQuoteClient? _compositeClient;
  String? _compositeFinnhubToken;
  String? _compositeAlphaVantageToken;
  String? _compositeTwelveDataToken;

  bool loading = true;
  String? error;
  bool ratesRefreshing = false;
  String? ratesSource;
  DateTime? ratesUpdatedAt;
  String? ratesError;

  bool householdSyncing = false;
  String? householdSyncError;
  String? householdSyncMessage;
  Timer? _householdPushTimer;
  bool _applyingRemote = false;
  bool _applyingUserCloud = false;
  StreamSubscription<AuthUser?>? _authSub;

  bool accountSyncing = false;
  String? accountSyncError;
  String? accountSyncMessage;
  DateTime? snapshotUpdatedAt;
  DateTime? lastCloudSyncedAt;

  /// Extra password (on top of sign-in). Off until the user turns it on, or
  /// until an existing encrypted copy is found.
  bool extraPasswordEncryptionEnabled = false;

  /// Sealed local ledger is present and this session has not unlocked it.
  bool localLedgerLocked = false;

  Uint8List? _localDek;
  VaultRecord? _localVaultRecord;
  Map<String, dynamic>? _pendingSeal;
  final VaultCrypto _ownedCrypto = VaultCrypto();

  VaultCrypto get _vaultCrypto => _ledgerVault?.crypto ?? _ownedCrypto;

  late AppSettings settings;
  List<HouseholdProfile> profiles = [];
  List<Account> accounts = [];
  List<SpendCategory> categories = [];
  List<MoneyTransaction> transactions = [];
  List<BudgetCategory> budgets = [];
  List<SavingsGoal> goals = [];
  List<CurrencyRate> rates = [];
  List<InvestmentHolding> holdings = [];
  List<ShareTransaction> shareTransactions = [];
  Map<String, CachedQuote> quotes = {};
  String? finnhubToken;
  String? alphaVantageToken;
  String? twelveDataToken;

  bool quotesRefreshing = false;
  String? quotesError;
  String? quotesSource;
  DateTime? quotesUpdatedAt;
  DateTime? quotesAutoRefreshAttemptedAt;

  /// Last successful quote refresh: session stamp, else newest cached fetch.
  DateTime? get lastSuccessfulQuoteRefresh => PortfolioMath.lastQuoteRefreshAt(
        quotesUpdatedAt: quotesUpdatedAt,
        quotes: quotes.values,
      );

  /// Same path as the Invest portfolio refresh button, if last success is
  /// older than 5 minutes. No-ops while a refresh is in flight or this
  /// eligibility window already attempted.
  Future<void> maybeAutoRefreshQuotes({DateTime? now}) async {
    if (visibleHoldings.isEmpty) return;
    final t = (now ?? DateTime.now()).toUtc();
    if (!PortfolioMath.shouldAutoRefreshQuotes(
      lastSuccessful: lastSuccessfulQuoteRefresh,
      refreshing: quotesRefreshing,
      lastAttempted: quotesAutoRefreshAttemptedAt,
      now: t,
    )) {
      return;
    }
    quotesAutoRefreshAttemptedAt = t;
    await refreshQuotes(force: true);
  }

  Future<void> init() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      Object? sealError;
      Map<String, dynamic>? sealed;
      try {
        sealed = await _store.loadSealed();
      } catch (e) {
        sealError = e;
      }
      if (sealError != null || sealed != null) {
        // Encrypted bytes win over any leftover plaintext. Never replace them
        // with an empty ledger when they cannot be read.
        _pendingSeal = sealed;
        localLedgerLocked = true;
        extraPasswordEncryptionEnabled = true;
        _seedEmpty();
        if (sealError != null) {
          error = 'Encrypted ledger could not be read. It was not replaced.';
        }
        quotes = await _store.loadQuotes();
        finnhubToken = await _store.loadFinnhubToken();
        alphaVantageToken = await _store.loadAlphaVantageToken();
        twelveDataToken = await _store.loadTwelveDataToken();
        return;
      }
      extraPasswordEncryptionEnabled = await _store.extraPasswordEnabled();
      final existing = await _store.load();
      if (existing == null) {
        _seedEmpty();
      } else {
        _hydrate(existing);
      }
      _ensureSupportedCurrencies();
      quotes = await _store.loadQuotes();
      finnhubToken = await _store.loadFinnhubToken();
      alphaVantageToken = await _store.loadAlphaVantageToken();
      twelveDataToken = await _store.loadTwelveDataToken();
      snapshotUpdatedAt = await _store.loadUpdatedAt();
      if (_auth.currentUser != null) {
        await _afterSignedIn();
      }
    } catch (e) {
      error = e.toString();
      if (!localLedgerLocked) _seedEmpty();
    } finally {
      await _settleWalkthroughForExistingLedger();
      loading = false;
      notifyListeners();
    }

    // A locked extra-password ledger must not be overwritten by startup sync.
    if (localLedgerLocked) return;

    // Online refresh at startup; keep offline defaults if it fails.
    if (refreshRatesOnInit) {
      await refreshRatesOnline();
    }
    if (settings.householdSharingEnabled) {
      await syncHousehold(pullOnly: true);
    }
    if (refreshRatesOnInit && holdings.isNotEmpty) {
      await refreshQuotes();
    }
  }

  void _hydrate(FinanceSnapshot snapshot) {
    settings = snapshot.settings;
    profiles = [...snapshot.profiles];
    accounts = [...snapshot.accounts];
    categories = [...snapshot.categories];
    transactions = [...snapshot.transactions]
      ..sort((a, b) => b.date.compareTo(a.date));
    budgets = [...snapshot.budgets];
    goals = [...snapshot.goals];
    rates = [...snapshot.rates];
    holdings = [...snapshot.holdings];
    shareTransactions = [...snapshot.shareTransactions]
      ..sort((a, b) => b.date.compareTo(a.date));
    _syncHoldingsFromLedger();
  }

  void _seedEmpty() {
    final you = HouseholdProfile.create('You', colorHex: 0xFF0B6E6E);
    final partner = HouseholdProfile.create('Partner', colorHex: 0xFFE39B2E);
    profiles = [you, partner];
    settings = AppSettings(
      mainCurrency: 'USD',
      activeProfileId: you.id,
      onboardingComplete: false,
    );
    rates = FxRateService.defaultRatesFor('USD');
    ratesSource = 'offline defaults (2026-08-02)';
    ratesUpdatedAt = DateTime.now().toUtc();
    categories = _defaultCategories();
    accounts = [];
    transactions = [];
    budgets = [];
    goals = [];
    holdings = [];
    shareTransactions = [];
  }

  void _ensureSupportedCurrencies() {
    final defaults = FxRateService.defaultRatesFor(settings.mainCurrency);
    final byCode = {for (final r in rates) r.code: r};
    for (final fallback in defaults) {
      byCode.putIfAbsent(fallback.code, () => fallback);
    }
    // Keep main at 1.
    byCode[settings.mainCurrency] = CurrencyRate(
      code: settings.mainCurrency,
      rateToMain: 1,
      updatedAt: byCode[settings.mainCurrency]?.updatedAt,
    );
    rates = [
      for (final code in SupportedCurrencies.codes)
        if (byCode.containsKey(code)) byCode[code]!,
    ];
  }

  Future<bool> refreshRatesOnline() async {
    ratesRefreshing = true;
    ratesError = null;
    notifyListeners();
    try {
      final result = await _fx.fetchRates(mainCurrency: settings.mainCurrency);
      final byCode = {for (final r in result.rates) r.code: r};
      // Preserve any custom currencies not in the feed.
      for (final existing in rates) {
        byCode.putIfAbsent(existing.code, () => existing);
      }
      rates = [
        for (final code in SupportedCurrencies.codes)
          if (byCode.containsKey(code)) byCode[code]!,
      ];
      ratesSource = result.source;
      ratesUpdatedAt = result.fetchedAt;
      await _persist();
      return true;
    } catch (e) {
      ratesError = 'Could not refresh online — using saved/offline rates.';
      notifyListeners();
      return false;
    } finally {
      ratesRefreshing = false;
      notifyListeners();
    }
  }

  List<SpendCategory> _defaultCategories() {
    return [
      SpendCategory.create(
        name: 'Salary',
        iconName: 'payments',
        colorHex: 0xFF6FAE8F,
        isIncome: true,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Other Income',
        iconName: 'south_west',
        colorHex: 0xFF3AAFA9,
        isIncome: true,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Housing',
        iconName: 'home',
        colorHex: 0xFF0B6E6E,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Groceries',
        iconName: 'local_grocery_store',
        colorHex: 0xFF6FAE8F,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Dining',
        iconName: 'restaurant',
        colorHex: 0xFFE39B2E,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Transport',
        iconName: 'directions_car',
        colorHex: 0xFF5C6BC0,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Subscriptions',
        iconName: 'subscriptions',
        colorHex: 0xFFD96B5F,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Health',
        iconName: 'favorite',
        colorHex: 0xFFD96B5F,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Fun',
        iconName: 'celebration',
        colorHex: 0xFFE39B2E,
        isIncome: false,
        isSystem: true,
      ),
      SpendCategory.create(
        name: 'Savings',
        iconName: 'savings',
        colorHex: 0xFF148F8F,
        isIncome: false,
        isSystem: true,
      ),
    ];
  }

  FinanceSnapshot get snapshot => FinanceSnapshot(
        settings: settings,
        profiles: profiles,
        accounts: accounts,
        categories: categories,
        transactions: transactions,
        budgets: budgets,
        goals: goals,
        rates: rates,
        holdings: holdings,
        shareTransactions: shareTransactions,
      );

  AuthUser? get signedInUser => _auth.currentUser;

  bool get cloudAccountsAvailable => _auth.isAvailable;

  bool get vaultEnabled => _ledgerVault != null;

  bool get vaultUnlocked => _ledgerVault?.isUnlocked ?? true;

  /// The extra password is opt-in from Settings. Sign-in does not ask for one.
  bool get vaultNeedsSetup => false;

  bool get vaultNeedsUnlock {
    final vault = _ledgerVault;
    return vault != null &&
        vault.metaLoaded &&
        vault.hasMeta &&
        !vault.isUnlocked &&
        !emailVerificationRequired;
  }

  bool get emailVerificationRequired =>
      _auth.currentUser?.needsEmailVerification ?? false;

  /// Recovery key for the unlocked extra password. Null until create or unlock.
  String? get recoveryKey => _ledgerVault?.recoveryKey ?? _localRecoveryKey;

  String? _localRecoveryKey;

  bool get _hasUploadableLocal =>
      settings.onboardingComplete ||
      accounts.isNotEmpty ||
      transactions.isNotEmpty ||
      budgets.isNotEmpty ||
      goals.isNotEmpty ||
      holdings.isNotEmpty ||
      shareTransactions.isNotEmpty;

  Future<void> _persist() async {
    await _writeLocalSnapshot();
    notifyListeners();
    if (!_applyingRemote && settings.householdSharingEnabled) {
      _scheduleHouseholdPush();
    }
  }

  Future<void> _writeLocalSnapshot() async {
    if (localLedgerLocked) return;
    snapshotUpdatedAt = DateTime.now().toUtc();
    await _saveLocalOnly();
    if (!_applyingUserCloud) {
      await _pushUserCloudIfSignedIn();
    }
  }

  /// Plaintext app storage, or the extra-password seal when that is on.
  Future<void> _saveLocalOnly() async {
    final dek = _localDek;
    final record = _localVaultRecord;
    final updatedAt = snapshotUpdatedAt ?? DateTime.now().toUtc();
    snapshotUpdatedAt = updatedAt;
    if (dek != null && record != null) {
      final packed = await LocalLedgerSeal.pack(
        crypto: _vaultCrypto,
        record: record,
        dek: dek,
        snapshot: snapshot,
        updatedAt: updatedAt,
      );
      await _store.saveSealed(packed);
      await _store.removePlaintextSnapshot();
      return;
    }
    await _store.save(snapshot, updatedAt: updatedAt);
  }

  bool get _cloudSyncBlocked {
    final user = _auth.currentUser;
    if (user == null) return true;
    if (user.needsEmailVerification) return true;
    if (localLedgerLocked) return true;
    final vault = _ledgerVault;
    // No password wrap: the account key can sync. A wrap that is still
    // locked must not be overwritten.
    if (vault != null && vault.hasMeta && !vault.isUnlocked) return true;
    return false;
  }

  Future<void> _pushUserCloudIfSignedIn() async {
    final user = _auth.currentUser;
    if (user == null || _applyingUserCloud) return;
    if (!_hasUploadableLocal) return;
    if (_cloudSyncBlocked) return;
    try {
      final updatedAt = snapshotUpdatedAt ?? DateTime.now().toUtc();
      snapshotUpdatedAt = updatedAt;
      await _userCloud.save(user.uid, snapshot, updatedAt: updatedAt);
      final vault = _ledgerVault;
      if (vault != null &&
          vault.hasMeta &&
          vault.isUnlocked &&
          _localVaultRecord != null) {
        await vault.persist(user.uid);
      }
      lastCloudSyncedAt = updatedAt;
      accountSyncError = null;
    } catch (e) {
      accountSyncError = 'Could not save online: $e';
    }
  }

  Future<void> _reconcileUserCloud() async {
    final user = _auth.currentUser;
    if (user == null) return;
    accountSyncing = true;
    accountSyncError = null;
    notifyListeners();
    try {
      final remote = await _userCloud.load(user.uid);
      await _healPasswordWrapIfStale(user.uid);
      if (remote == null) {
        if (_hasUploadableLocal) {
          await _pushUserCloudIfSignedIn();
          accountSyncMessage = 'Uploaded this device to your account';
        }
        return;
      }

      final localUpdated = snapshotUpdatedAt;
      final cloudIsNewer = localUpdated == null ||
          remote.updatedAt.isAfter(localUpdated);
      final shouldApplyCloud = !_hasUploadableLocal || cloudIsNewer;

      if (shouldApplyCloud) {
        _applyingUserCloud = true;
        _hydrate(remote.snapshot);
        _ensureSupportedCurrencies();
        // Fresh devices should not sit on onboarding after loading a real ledger.
        if (!settings.onboardingComplete && _hasUploadableLocal) {
          settings = settings.copyWith(onboardingComplete: true);
        }
        snapshotUpdatedAt = remote.updatedAt.toUtc();
        await _saveLocalOnly();
        lastCloudSyncedAt = snapshotUpdatedAt;
        _applyingUserCloud = false;
        accountSyncMessage = 'Loaded from your account';
      } else {
        await _pushUserCloudIfSignedIn();
        accountSyncMessage = 'Uploaded this device to your account';
      }
    } catch (e) {
      accountSyncError = 'Could not sync online: $e';
    } finally {
      accountSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _afterSignedIn() async {
    final user = _auth.currentUser;
    if (user == null) return;
    if (user.needsEmailVerification) {
      accountSyncing = false;
      accountSyncMessage =
          'Check ${user.email ?? 'your inbox'} and verify it before sync. '
          'Zentho will not upload until the address is verified.';
      notifyListeners();
      return;
    }
    if (localLedgerLocked) return;
    final vault = _ledgerVault;
    if (vault != null) {
      await vault.prepare(user.uid);
      if (!vault.hasMeta && _localVaultRecord != null && _localDek != null) {
        final recovery = _localRecoveryKey;
        if (recovery != null) {
          vault.adopt(
            record: _localVaultRecord!,
            dek: _localDek!,
            recoveryKey: recovery,
          );
          await vault.persist(user.uid);
        }
      }
      if (vault.hasMeta) {
        extraPasswordEncryptionEnabled = true;
        await _store.setExtraPasswordEnabled(true);
      }
      if (vault.hasMeta && !vault.isUnlocked) {
        accountSyncing = false;
        accountSyncMessage =
            'Enter your extra password to open the encrypted copy. '
            'A forgotten password cannot be recovered.';
        notifyListeners();
        return;
      }
    }
    await _reconcileUserCloud();
  }

  /// A password wrap whose data key does not open the online copy is stale.
  /// If this device still has the extra-password seal, rewrite the copy with
  /// that key. Otherwise the wrap is removed and the account key stands.
  Future<void> _healPasswordWrapIfStale(String uid) async {
    final cloud = _userCloud;
    final vault = _ledgerVault;
    if (cloud is! EncryptingUserCloudStore || vault == null) return;
    if (!cloud.lastLoadUsedAccountKeyDespiteVault) return;
    final sealed = _pendingSeal ?? await _store.loadSealed();
    if (sealed != null || _localVaultRecord != null) {
      if (vault.dek != null) {
        await _pushUserCloudIfSignedIn();
      }
      return;
    }
    await vault.delete(uid);
    extraPasswordEncryptionEnabled = false;
    await _store.setExtraPasswordEnabled(false);
  }

  void _requireEmail(String email) {
    final trimmed = email.trim();
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
    if (!ok) {
      throw const SignInException('Enter a valid email address.');
    }
  }

  void _requirePassword(String password) {
    if (password.length < 8 || password.trim().length < 8) {
      throw const SignInException(
        'Use a password of at least 8 characters.',
      );
    }
  }

  Future<void> signInWithGoogle() async {
    accountSyncError = null;
    accountSyncing = true;
    notifyListeners();
    try {
      await _auth.signInWithGoogle();
    } catch (e) {
      accountSyncError = 'Google sign-in failed: ${signInErrorMessage(e)}';
      accountSyncing = false;
      notifyListeners();
      rethrow;
    }
    await _afterSignedIn();
  }

  Future<void> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    _requireEmail(email);
    _requirePassword(password);
    accountSyncError = null;
    accountSyncing = true;
    notifyListeners();
    try {
      await _auth.signUpWithEmail(email: email, password: password);
    } catch (e) {
      accountSyncError = signInErrorMessage(e);
      accountSyncing = false;
      notifyListeners();
      rethrow;
    }
    await _afterSignedIn();
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _requireEmail(email);
    if (password.isEmpty) {
      throw const SignInException('Enter your email and password.');
    }
    accountSyncError = null;
    accountSyncing = true;
    notifyListeners();
    try {
      await _auth.signInWithEmail(email: email, password: password);
    } catch (e) {
      accountSyncError = signInErrorMessage(e);
      accountSyncing = false;
      notifyListeners();
      rethrow;
    }
    await _afterSignedIn();
  }

  Future<void> resendVerificationEmail() async {
    await _auth.sendEmailVerification();
    accountSyncMessage = 'Verification email sent.';
    notifyListeners();
  }

  Future<void> refreshEmailVerification() async {
    accountSyncing = true;
    accountSyncError = null;
    notifyListeners();
    try {
      await _auth.reloadUser();
    } catch (e) {
      accountSyncError = signInErrorMessage(e);
      accountSyncing = false;
      notifyListeners();
      rethrow;
    }
    await _afterSignedIn();
  }

  Future<String> createSyncPassphrase(String passphrase) {
    return enableExtraPasswordEncryption(passphrase);
  }

  /// Turns the extra password on. Local data is sealed first and checked
  /// before the plaintext copy is removed. The online copy, when signed in,
  /// is rewritten with the same key.
  Future<String> enableExtraPasswordEncryption(String passphrase) async {
    if (localLedgerLocked) {
      throw const SignInException(
        'Unlock the ledger before changing the extra password.',
      );
    }
    if (_localVaultRecord != null) {
      throw const SignInException(
        'Extra password encryption is already on for this device.',
      );
    }
    final user = _auth.currentUser;
    final vault = _ledgerVault;
    if (user != null && user.needsEmailVerification) {
      throw const SignInException('Verify your email before encrypting sync.');
    }
    if (vault != null && vault.hasMeta && !vault.isUnlocked) {
      throw const SignInException(
        'Unlock the extra password before changing it.',
      );
    }
    late final VaultCreated created;
    try {
      created = await _vaultCrypto.create(passphrase);
    } on VaultCryptoException catch (e) {
      throw SignInException(e.message);
    }
    final updatedAt = DateTime.now().toUtc();
    final packed = await LocalLedgerSeal.pack(
      crypto: _vaultCrypto,
      record: created.record,
      dek: created.dek,
      snapshot: snapshot,
      updatedAt: updatedAt,
    );
    await _store.saveSealed(packed);
    try {
      final check = await LocalLedgerSeal.open(
        crypto: _vaultCrypto,
        stored: packed,
        passphrase: passphrase,
      );
      if (check.snapshot.accounts.length != accounts.length ||
          check.snapshot.transactions.length != transactions.length) {
        throw const VaultCryptoException(
          'Could not verify the encrypted copy. Nothing was changed.',
        );
      }
    } catch (e) {
      await _store.clearSealed();
      if (e is VaultCryptoException) throw SignInException(e.message);
      rethrow;
    }

    _localDek = created.dek;
    _localVaultRecord = created.record;
    _localRecoveryKey = created.recoveryKey;
    snapshotUpdatedAt = updatedAt;
    extraPasswordEncryptionEnabled = true;
    localLedgerLocked = false;
    await _store.setExtraPasswordEnabled(true);
    await _store.removePlaintextSnapshot();

    if (user != null && vault != null) {
      vault.adopt(
        record: created.record,
        dek: created.dek,
        recoveryKey: created.recoveryKey,
      );
      try {
        await _pushUserCloudIfSignedIn();
        await vault.persist(user.uid);
      } catch (e) {
        accountSyncError =
            'Encrypted on this device. The online copy could not be updated: $e';
      }
    }
    notifyListeners();
    return created.recoveryKey;
  }

  /// Turns the extra password off. The password is checked before anything is
  /// deleted. Plaintext is written back, then the seal and the cloud wrap go.
  Future<void> disableExtraPasswordEncryption(String passphrase) async {
    final user = _auth.currentUser;
    final vault = _ledgerVault;
    final sealed = _pendingSeal ?? await _store.loadSealed();
    final cloudWrapped = vault != null && vault.hasMeta;

    if (sealed == null && !cloudWrapped) {
      extraPasswordEncryptionEnabled = false;
      await _store.setExtraPasswordEnabled(false);
      notifyListeners();
      return;
    }
    if (cloudWrapped && user == null) {
      throw const SignInException(
        'Sign in to turn off the extra password. The online copy is still encrypted.',
      );
    }
    if (vault != null && cloudWrapped && user != null) {
      try {
        await vault.unlock(user.uid, passphrase);
      } on VaultCryptoException catch (e) {
        throw SignInException(e.message);
      }
    }

    if (sealed != null) {
      try {
        final opened = await LocalLedgerSeal.open(
          crypto: _vaultCrypto,
          stored: sealed,
          passphrase: passphrase,
        );
        _hydrate(opened.snapshot);
        _ensureSupportedCurrencies();
        snapshotUpdatedAt = opened.updatedAt;
      } on VaultCryptoException catch (e) {
        throw SignInException(e.message);
      }
    } else if (cloudWrapped) {
      await _reconcileUserCloud();
    } else {
      throw const SignInException(
        'Enter the extra password to turn encryption off.',
      );
    }

    // Password matched. Rewrite the online copy before dropping the wrap.
    final updatedAt = snapshotUpdatedAt ?? DateTime.now().toUtc();
    snapshotUpdatedAt = updatedAt;
    if (user != null && cloudWrapped) {
      final accountKey = await AccountLedgerKey.derive(
        _vaultCrypto.cipher,
        user.uid,
      );
      final cloud = _userCloud;
      if (cloud is EncryptingUserCloudStore) {
        await cloud.saveWithKey(
          user.uid,
          snapshot,
          key: accountKey,
          updatedAt: updatedAt,
        );
      } else {
        await cloud.save(user.uid, snapshot, updatedAt: updatedAt);
      }
      await vault.delete(user.uid);
    }

    _localDek = null;
    _localVaultRecord = null;
    _localRecoveryKey = null;
    _pendingSeal = null;
    localLedgerLocked = false;
    await _store.save(snapshot, updatedAt: updatedAt);
    await _store.clearSealed();
    extraPasswordEncryptionEnabled = false;
    await _store.setExtraPasswordEnabled(false);
    notifyListeners();
  }

  /// Opens a sealed on-device ledger. A wrong password changes nothing.
  Future<void> unlockLocalLedger(String passphrase) async {
    final stored = _pendingSeal ?? await _store.loadSealed();
    if (stored == null) {
      throw const SignInException('There is no extra-password ledger on this device.');
    }
    final LocalLedgerSeal opened;
    try {
      opened = await LocalLedgerSeal.open(
        crypto: _vaultCrypto,
        stored: stored,
        passphrase: passphrase,
      );
    } on VaultCryptoException catch (e) {
      throw SignInException(e.message);
    }
    _localDek = opened.dek;
    _localVaultRecord = opened.record;
    _localRecoveryKey = opened.recoveryKey;
    _pendingSeal = null;
    localLedgerLocked = false;
    extraPasswordEncryptionEnabled = true;
    _hydrate(opened.snapshot);
    _ensureSupportedCurrencies();
    snapshotUpdatedAt = opened.updatedAt;
    await _store.removePlaintextSnapshot();
    final vault = _ledgerVault;
    if (vault != null) {
      vault.adopt(
        record: opened.record,
        dek: opened.dek,
        recoveryKey: opened.recoveryKey,
      );
    }
    notifyListeners();
    if (_auth.currentUser != null) {
      await _afterSignedIn();
    }
  }

  Future<void> unlockSyncPassphrase(String passphrase) async {
    final user = _auth.currentUser;
    final vault = _ledgerVault;
    if (user == null || vault == null) {
      throw const SignInException('Sign in before unlocking.');
    }
    try {
      await vault.unlock(user.uid, passphrase);
    } on VaultCryptoException catch (e) {
      throw SignInException(e.message);
    }
    extraPasswordEncryptionEnabled = true;
    await _store.setExtraPasswordEnabled(true);
    await _adoptLocalSealIfPasswordMatches(passphrase);
    await _reconcileUserCloud();
  }

  Future<void> _adoptLocalSealIfPasswordMatches(String passphrase) async {
    final stored = _pendingSeal ?? await _store.loadSealed();
    if (stored == null) return;
    try {
      final opened = await LocalLedgerSeal.open(
        crypto: _vaultCrypto,
        stored: stored,
        passphrase: passphrase,
      );
      _localDek = opened.dek;
      _localVaultRecord = opened.record;
      _localRecoveryKey = opened.recoveryKey;
      localLedgerLocked = false;
      _pendingSeal = null;
    } on VaultCryptoException {
      // The on-device seal uses a different password. Leave it in place.
    }
  }

  Future<void> unlockWithRecoveryKey(String recoveryKey) async {
    final user = _auth.currentUser;
    final vault = _ledgerVault;
    if (user == null || vault == null) {
      throw const SignInException('Sign in before unlocking.');
    }
    try {
      await vault.unlockWithRecoveryKey(user.uid, recoveryKey);
    } on VaultCryptoException catch (e) {
      throw SignInException(e.message);
    }
    await _reconcileUserCloud();
  }

  Future<void> deleteCloudAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const SignInException('Sign in before deleting the account.');
    }
    accountSyncing = true;
    accountSyncError = null;
    notifyListeners();
    try {
      await _ledgerVault?.delete(user.uid);
      await _userCloud.deleteUserData(user.uid);
      final householdId = settings.householdCloudId;
      if (householdId != null && householdId.isNotEmpty) {
        try {
          await _householdCloud.delete(householdId);
        } catch (_) {
          // The login and personal ledger are the account-deletion contract.
        }
      }
      await _auth.deleteAccount();
      _ledgerVault?.lock();
      lastCloudSyncedAt = null;
      accountSyncMessage =
          'Account deleted. The copy on this device is still here until you clear all data.';
    } catch (e) {
      accountSyncError = signInErrorMessage(e);
      rethrow;
    } finally {
      accountSyncing = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    _ledgerVault?.lock();
    lastCloudSyncedAt = null;
    accountSyncMessage = null;
    accountSyncError = null;
    notifyListeners();
  }

  QuoteClient get _quoteClient {
    final injected = _injectedQuoteClient;
    if (injected != null) return injected;
    final yahoo = _yahooClient ??= YahooQuoteClient();
    if (_compositeClient == null ||
        _compositeFinnhubToken != finnhubToken ||
        _compositeAlphaVantageToken != alphaVantageToken ||
        _compositeTwelveDataToken != twelveDataToken) {
      _compositeClient = CompositeQuoteClient.fromTokens(
        yahoo: yahoo,
        skipYahoo: kIsWeb,
        userToken: finnhubToken,
        alphaVantageUserToken: alphaVantageToken,
        twelveDataUserToken: twelveDataToken,
      );
      _compositeFinnhubToken = finnhubToken;
      _compositeAlphaVantageToken = alphaVantageToken;
      _compositeTwelveDataToken = twelveDataToken;
    }
    return _compositeClient!;
  }

  void _scheduleHouseholdPush() {
    _householdPushTimer?.cancel();
    _householdPushTimer = Timer(const Duration(milliseconds: 900), () {
      unawaited(syncHousehold(pushOnly: true));
    });
  }

  Future<void> completeOnboarding({
    required String mainCurrency,
    required String primaryName,
    String? partnerName,
    required Account starterAccount,
  }) async {
    final you = HouseholdProfile.create(primaryName, colorHex: 0xFF0B6E6E);
    final profilesList = <HouseholdProfile>[you];
    if (partnerName != null && partnerName.trim().isNotEmpty) {
      profilesList.add(
        HouseholdProfile.create(partnerName.trim(), colorHex: 0xFFE39B2E),
      );
    }
    profiles = profilesList;
    settings = AppSettings(
      mainCurrency: mainCurrency,
      activeProfileId: you.id,
      onboardingComplete: true,
    );
    rates = FxRateService.defaultRatesFor(mainCurrency);
    ratesSource = 'offline defaults (2026-08-02)';
    ratesUpdatedAt = DateTime.now().toUtc();
    accountSyncError = null;
    accounts = [
      Account(
        id: starterAccount.id,
        name: starterAccount.name,
        type: starterAccount.type,
        currencyCode: starterAccount.currencyCode,
        openingBalance: starterAccount.openingBalance,
        ownerProfileId: you.id,
        visibility: starterAccount.visibility,
        includeInNetWorth: starterAccount.includeInNetWorth,
      ),
    ];
    // A fresh ledger starts empty: no demo transactions, budgets, or goals.
    transactions = [];
    budgets = [];
    goals = [];
    holdings = [];
    shareTransactions = [];
    // Before notify, so the first main-app frame can show the tour.
    await _store.markWalkthroughPending();
    await _persist();
    await refreshRatesOnline();
  }

  Future<void> setActiveProfile(String profileId) async {
    settings = settings.copyWith(activeProfileId: profileId);
    await _persist();
  }

  Future<void> setVisibilityFilters({bool? showShared, bool? showPrivate}) async {
    settings = settings.copyWith(
      showShared: showShared,
      showPrivate: showPrivate,
    );
    await _persist();
  }

  Future<void> setMainCurrency(String code) async {
    settings = settings.copyWith(mainCurrency: code);
    rates = FxRateService.defaultRatesFor(code);
    ratesSource = 'offline defaults (awaiting refresh)';
    await _persist();
    await refreshRatesOnline();
  }

  Future<void> upsertRate(CurrencyRate rate) async {
    final others = rates.where((r) => r.code != rate.code).toList();
    rates = [...others, rate];
    await _persist();
  }

  Future<void> addProfile(String name) async {
    profiles = [...profiles, HouseholdProfile.create(name)];
    await _persist();
  }

  Future<void> updateProfile(HouseholdProfile profile) async {
    profiles = [
      for (final p in profiles)
        if (p.id == profile.id) profile else p,
    ];
    await _persist();
  }

  Future<void> renameActiveProfile(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final current = profiles.where((p) => p.id == settings.activeProfileId);
    if (current.isEmpty) return;
    await updateProfile(current.first.copyWith(name: trimmed));
  }

  /// Wipes all local data and returns the app to onboarding.
  Future<void> clearAllData({bool deleteRemoteHousehold = true}) async {
    _householdPushTimer?.cancel();
    if (deleteRemoteHousehold && settings.householdSharingEnabled) {
      try {
        await _householdCloud.delete(settings.householdCloudId!);
      } catch (_) {
        // Local clear still proceeds if remote delete fails.
      }
    }
    await _store.clear();
    localLedgerLocked = false;
    extraPasswordEncryptionEnabled = false;
    _localDek = null;
    _localVaultRecord = null;
    _localRecoveryKey = null;
    _pendingSeal = null;
    _seedEmpty();
    householdSyncError = null;
    householdSyncMessage = null;
    quotes = {};
    finnhubToken = null;
    alphaVantageToken = null;
    twelveDataToken = null;
    quotesError = null;
    quotesSource = null;
    quotesUpdatedAt = null;
    quotesAutoRefreshAttemptedAt = null;
    snapshotUpdatedAt = DateTime.now().toUtc();
    lastCloudSyncedAt = null;
    accountSyncMessage = null;
    accountSyncError = null;
    await _store.save(snapshot, updatedAt: snapshotUpdatedAt);
    notifyListeners();
  }

  HouseholdProfile? get activeProfile {
    for (final p in profiles) {
      if (p.id == settings.activeProfileId) return p;
    }
    return profiles.isEmpty ? null : profiles.first;
  }

  String? householdShareLink({Uri? base}) {
    if (!settings.householdSharingEnabled) return null;
    return HouseholdInvite.buildShareLink(
      cloudId: settings.householdCloudId!,
      inviteKey: settings.householdInviteKey!,
      base: base,
    );
  }

  /// Creates (or refreshes) a shareable household cloud document.
  Future<String> enableHouseholdSharing({Uri? base}) async {
    householdSyncing = true;
    householdSyncError = null;
    notifyListeners();
    try {
      final inviteKey = settings.householdInviteKey?.isNotEmpty == true
          ? settings.householdInviteKey!
          : _uuid.v4().replaceAll('-', '').substring(0, 12);
      final updatedAt = DateTime.now().toUtc();
      final doc = HouseholdCloudDocument(
        inviteKey: inviteKey,
        updatedAt: updatedAt,
        snapshot: snapshot.copyWithSettings(
          settings.copyWith(
            householdCloudId: settings.householdCloudId,
            householdInviteKey: inviteKey,
            householdUpdatedAt: updatedAt,
          ),
        ),
      );

      String cloudId;
      if (settings.householdCloudId != null &&
          settings.householdCloudId!.isNotEmpty) {
        cloudId = settings.householdCloudId!;
        final sealed = await _householdSealer.seal(doc);
        try {
          await _householdCloud.update(cloudId, sealed);
        } on StateError {
          cloudId = await _householdCloud.create(sealed);
        }
      } else {
        cloudId = await _householdCloud.create(await _householdSealer.seal(doc));
      }

      settings = settings.copyWith(
        householdCloudId: cloudId,
        householdInviteKey: inviteKey,
        householdUpdatedAt: updatedAt,
      );
      _applyingRemote = true;
      await _writeLocalSnapshot();
      _applyingRemote = false;
      householdSyncMessage = 'Household sharing on';
      notifyListeners();
      return HouseholdInvite.buildShareLink(
        cloudId: cloudId,
        inviteKey: inviteKey,
        base: base,
      );
    } catch (e) {
      householdSyncError = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      householdSyncing = false;
      notifyListeners();
    }
  }

  Future<void> disableHouseholdSharing({bool deleteRemote = false}) async {
    _householdPushTimer?.cancel();
    if (deleteRemote && settings.householdCloudId != null) {
      try {
        await _householdCloud.delete(settings.householdCloudId!);
      } catch (_) {}
    }
    settings = settings.copyWith(
      householdCloudId: null,
      householdInviteKey: null,
      householdUpdatedAt: null,
    );
    householdSyncMessage = 'Household sharing off';
    householdSyncError = null;
    _applyingRemote = true;
    await _writeLocalSnapshot();
    _applyingRemote = false;
    notifyListeners();
  }

  Future<void> _settleWalkthroughForExistingLedger() async {
    if (!settings.onboardingComplete) return;
    final seen = await _store.walkthroughSeen();
    final pending = await _store.walkthroughPending();
    if (!seen && !pending) {
      // Upgrade: this ledger was already in use before the tour existed.
      await _store.markWalkthroughSeen();
    }
  }

  /// Joins a household from an invite link / codes and becomes a new member.
  Future<void> joinHousehold({
    required String cloudId,
    required String inviteKey,
    required String displayName,
  }) async {
    final firstEntry = !settings.onboardingComplete;
    householdSyncing = true;
    householdSyncError = null;
    notifyListeners();
    try {
      final raw = await _householdCloud.read(cloudId);
      if (raw == null) {
        throw StateError('Invite link expired or household not found');
      }
      final remote = await _householdSealer.open(raw, inviteKey: inviteKey);
      if (remote.inviteKey != inviteKey) {
        throw StateError('Invite key does not match this household');
      }

      final name = displayName.trim().isEmpty ? 'Member' : displayName.trim();
      final me = HouseholdProfile.create(name, colorHex: 0xFFE39B2E);
      final remoteSnapshot = remote.snapshot;
      final mergedProfiles = [...remoteSnapshot.profiles, me];

      _applyingRemote = true;
      _hydrate(
        FinanceSnapshot(
          settings: remoteSnapshot.settings.copyWith(
            activeProfileId: me.id,
            onboardingComplete: true,
            householdCloudId: cloudId,
            householdInviteKey: inviteKey,
            householdUpdatedAt: remote.updatedAt,
            showPrivate: true,
            showShared: true,
          ),
          profiles: mergedProfiles,
          accounts: remoteSnapshot.accounts,
          categories: remoteSnapshot.categories,
          transactions: remoteSnapshot.transactions,
          budgets: remoteSnapshot.budgets,
          goals: remoteSnapshot.goals,
          rates: remoteSnapshot.rates,
          holdings: remoteSnapshot.holdings,
          shareTransactions: remoteSnapshot.shareTransactions,
        ),
      );
      _ensureSupportedCurrencies();
      await _writeLocalSnapshot();
      _applyingRemote = false;
      if (firstEntry && !await _store.walkthroughSeen()) {
        await _store.markWalkthroughPending();
      }

      // Publish the new member so the host sees them.
      await syncHousehold(pushOnly: true);
      householdSyncMessage = 'Joined household as $name';
    } catch (e) {
      householdSyncError = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      householdSyncing = false;
      notifyListeners();
    }
  }

  /// Pulls and/or pushes the shared household document (last-write-wins).
  Future<void> syncHousehold({
    bool pullOnly = false,
    bool pushOnly = false,
  }) async {
    if (!settings.householdSharingEnabled) return;
    if (householdSyncing && !pushOnly) return;

    householdSyncing = true;
    householdSyncError = null;
    notifyListeners();
    try {
      final cloudId = settings.householdCloudId!;
      final inviteKey = settings.householdInviteKey!;
      final localActive = settings.activeProfileId;
      final localUpdated = settings.householdUpdatedAt;

      if (!pushOnly) {
        final raw = await _householdCloud.read(cloudId);
        if (raw != null) {
          final remote = await _householdSealer.open(
            raw,
            inviteKey: inviteKey,
          );
          if (remote.inviteKey != inviteKey) {
            throw StateError('Remote household invite key mismatch');
          }
          final remoteIsNewer = localUpdated == null ||
              remote.updatedAt.isAfter(localUpdated.add(const Duration(milliseconds: 1)));
          if (remoteIsNewer) {
            final keepActive = remote.snapshot.profiles
                    .any((p) => p.id == localActive)
                ? localActive
                : remote.snapshot.settings.activeProfileId;
            _applyingRemote = true;
            _hydrate(
              FinanceSnapshot(
                settings: remote.snapshot.settings.copyWith(
                  activeProfileId: keepActive,
                  householdCloudId: cloudId,
                  householdInviteKey: inviteKey,
                  householdUpdatedAt: remote.updatedAt,
                  onboardingComplete: true,
                ),
                profiles: remote.snapshot.profiles,
                accounts: remote.snapshot.accounts,
                categories: remote.snapshot.categories,
                transactions: remote.snapshot.transactions,
                budgets: remote.snapshot.budgets,
                goals: remote.snapshot.goals,
                rates: remote.snapshot.rates,
                holdings: remote.snapshot.holdings,
                shareTransactions: remote.snapshot.shareTransactions,
              ),
            );
            _ensureSupportedCurrencies();
            await _writeLocalSnapshot();
            _applyingRemote = false;
            householdSyncMessage = 'Household updated from link';
          }
        }
      }

      if (!pullOnly) {
        final updatedAt = DateTime.now().toUtc();
        final doc = HouseholdCloudDocument(
          inviteKey: inviteKey,
          updatedAt: updatedAt,
          snapshot: snapshot.copyWithSettings(
            settings.copyWith(
              householdCloudId: cloudId,
              householdInviteKey: inviteKey,
              householdUpdatedAt: updatedAt,
            ),
          ),
        );
        final sealed = await _householdSealer.seal(doc);
        try {
          await _householdCloud.update(cloudId, sealed);
        } on StateError {
          final newId = await _householdCloud.create(sealed);
          settings = settings.copyWith(
            householdCloudId: newId,
            householdUpdatedAt: updatedAt,
          );
          householdSyncMessage =
              'Share link refreshed — copy the new link from User';
          _applyingRemote = true;
          await _writeLocalSnapshot();
          _applyingRemote = false;
          householdSyncing = false;
          notifyListeners();
          return;
        }
        settings = settings.copyWith(householdUpdatedAt: updatedAt);
        _applyingRemote = true;
        await _writeLocalSnapshot();
        _applyingRemote = false;
        householdSyncMessage = 'Household synced';
      }
    } catch (e) {
      householdSyncError = e.toString();
    } finally {
      householdSyncing = false;
      notifyListeners();
    }
  }

  Future<void> addAccount(Account account) async {
    accounts = [...accounts, account];
    if (!rates.any((r) => r.code == account.currencyCode)) {
      rates = [
        ...rates,
        CurrencyRate(code: account.currencyCode, rateToMain: 1),
      ];
    }
    await _persist();
  }

  Future<void> updateAccount(Account account) async {
    accounts = [
      for (final a in accounts)
        if (a.id == account.id) account else a,
    ];
    if (!rates.any((r) => r.code == account.currencyCode)) {
      rates = [
        ...rates,
        CurrencyRate(code: account.currencyCode, rateToMain: 1),
      ];
    }
    await _persist();
  }

  /// Transactions booked on [id] (or transferring into it).
  int transactionCountForAccount(String id) =>
      transactions.where((t) => t.accountId == id || t.transferAccountId == id)
          .length;

  /// Removes the account together with its transactions so Home / Reports
  /// stop counting money that no longer belongs to any account. Holdings
  /// linked to it are kept and simply unlinked.
  Future<void> deleteAccount(String id) async {
    accounts = accounts.where((a) => a.id != id).toList();
    transactions = transactions
        .where((t) => t.accountId != id && t.transferAccountId != id)
        .toList();
    holdings = [
      for (final h in holdings)
        if (h.accountId == id) h.copyWith(accountId: null) else h,
    ];
    await _persist();
  }

  Future<void> addTransaction(MoneyTransaction tx) async {
    _ensureRateFor(tx.currencyCode);
    transactions = [tx, ...transactions]
      ..sort((a, b) => b.date.compareTo(a.date));
    await _persist();
  }

  Future<void> updateTransaction(MoneyTransaction tx) async {
    _ensureRateFor(tx.currencyCode);
    transactions = [
      for (final t in transactions)
        if (t.id == tx.id) tx else t,
    ]..sort((a, b) => b.date.compareTo(a.date));
    await _persist();
  }

  void _ensureRateFor(String code) {
    if (rates.any((r) => r.code == code)) return;
    final defaults = FxRateService.defaultRatesFor(settings.mainCurrency);
    final fallback = defaults.firstWhere(
      (r) => r.code == code,
      orElse: () => CurrencyRate(code: code, rateToMain: 1),
    );
    rates = [...rates, fallback];
  }

  Future<void> deleteTransaction(String id) async {
    transactions = transactions.where((t) => t.id != id).toList();
    await _persist();
  }

  Future<void> upsertBudget(BudgetCategory budget) async {
    final byId = budgets.indexWhere((b) => b.id == budget.id);
    if (byId >= 0) {
      final copy = [...budgets];
      copy[byId] = budget;
      budgets = copy;
      await _persist();
      return;
    }

    final existingIndex = budgets.indexWhere(
      (b) =>
          b.categoryId == budget.categoryId &&
          b.monthKey == budget.monthKey &&
          b.visibility == budget.visibility &&
          b.ownerProfileId == budget.ownerProfileId,
    );
    if (existingIndex >= 0) {
      final copy = [...budgets];
      copy[existingIndex] = budget;
      budgets = copy;
    } else {
      budgets = [...budgets, budget];
    }
    await _persist();
  }

  Future<void> deleteBudget(String id) async {
    budgets = budgets.where((b) => b.id != id).toList();
    await _persist();
  }

  Future<void> addGoal(SavingsGoal goal) async {
    goals = [...goals, goal];
    await _persist();
  }

  Future<void> updateGoal(SavingsGoal goal) async {
    goals = [
      for (final g in goals)
        if (g.id == goal.id) goal else g,
    ];
    await _persist();
  }

  Future<void> updateGoalProgress(String id, double currentAmount) async {
    goals = [
      for (final g in goals)
        if (g.id == id) g.copyWith(currentAmount: currentAmount) else g,
    ];
    await _persist();
  }

  Future<void> deleteGoal(String id) async {
    goals = goals.where((g) => g.id != id).toList();
    await _persist();
  }

  Future<void> addHolding(InvestmentHolding holding) async {
    holdings = [...holdings, holding];
    if (holding.shares > 0) {
      shareTransactions = [
        PortfolioMath.openingBuyFor(holding),
        ...shareTransactions,
      ]..sort((a, b) => b.date.compareTo(a.date));
    }
    _syncHoldingsFromLedger();
    _ensureRateFor(holding.currencyCode);
    await _persist();
    await refreshQuotes(symbols: [holding.ticker], force: true);
  }

  Future<void> updateHolding(InvestmentHolding holding) async {
    final previous = holdings.where((h) => h.id == holding.id);
    final existing = previous.isEmpty ? null : previous.first;
    final hasLedger = shareTransactions.any((t) => t.holdingId == holding.id);
    holdings = [
      for (final h in holdings)
        if (h.id == holding.id)
          hasLedger
              ? holding.copyWith(
                  shares: existing?.shares ?? holding.shares,
                  averageCostPerShare:
                      existing?.averageCostPerShare ??
                      holding.averageCostPerShare,
                )
              : holding
        else
          h,
    ];
    _syncHoldingsFromLedger();
    _ensureRateFor(holding.currencyCode);
    await _persist();
    await refreshQuotes(symbols: [holding.ticker]);
  }

  Future<void> deleteHolding(String id) async {
    holdings = holdings.where((h) => h.id != id).toList();
    shareTransactions =
        shareTransactions.where((t) => t.holdingId != id).toList();
    await _persist();
  }

  InvestmentHolding? holdingById(String id) {
    for (final h in holdings) {
      if (h.id == id) return h;
    }
    return null;
  }

  void _syncHoldingsFromLedger() {
    holdings = PortfolioMath.holdingsWithLedger(holdings, shareTransactions);
  }

  Future<String?> addShareTransaction(ShareTransaction tx) async {
    final holding = holdingById(tx.holdingId);
    if (holding == null) return 'Choose a holding';
    var next = [...shareTransactions];
    final hasLedger = next.any((t) => t.holdingId == holding.id);
    if (!hasLedger && holding.shares > 0) {
      next = [
        PortfolioMath.openingBuyFor(
          holding,
          date: tx.date.subtract(const Duration(seconds: 1)),
        ),
        ...next,
      ];
    }
    next = [tx, ...next];
    final error = PortfolioMath.validateShareLedger(
      holding: holding,
      transactions: next,
    );
    if (error != null) return error;
    shareTransactions = next..sort((a, b) => b.date.compareTo(a.date));
    _syncHoldingsFromLedger();
    _ensureRateFor(holding.currencyCode);
    await _persist();
    await refreshQuotes(symbols: [holding.ticker]);
    return null;
  }

  Future<String?> updateShareTransaction(ShareTransaction tx) async {
    final holding = holdingById(tx.holdingId);
    if (holding == null) return 'Choose a holding';
    final next = [
      for (final t in shareTransactions)
        if (t.id == tx.id) tx else t,
    ];
    final error = PortfolioMath.validateShareLedger(
      holding: holding,
      transactions: next,
    );
    if (error != null) return error;
    shareTransactions = next..sort((a, b) => b.date.compareTo(a.date));
    _syncHoldingsFromLedger();
    _ensureRateFor(holding.currencyCode);
    await _persist();
    await refreshQuotes(symbols: [holding.ticker]);
    return null;
  }

  Future<String?> deleteShareTransaction(String id) async {
    ShareTransaction? target;
    for (final t in shareTransactions) {
      if (t.id == id) {
        target = t;
        break;
      }
    }
    if (target == null) return null;
    final holding = holdingById(target.holdingId);
    final next = shareTransactions.where((t) => t.id != id).toList();
    if (holding != null) {
      final error = PortfolioMath.validateShareLedger(
        holding: holding,
        transactions: next,
      );
      if (error != null) return error;
    }
    shareTransactions = next;
    _syncHoldingsFromLedger();
    await _persist();
    return null;
  }

  /// Creates a ticker shell (if needed) then records [tx] against it.
  Future<String?> addShareTransactionForTicker({
    required String ticker,
    required String displayName,
    required String currencyCode,
    required VisibilityScope visibility,
    String? accountId,
    bool includeInNetWorth = true,
    required ShareTransactionType type,
    required DateTime date,
    double shares = 0,
    double pricePerShare = 0,
    double amount = 0,
    double fee = 0,
    String notes = '',
    String? holdingId,
  }) async {
    final symbol = ticker.trim().toUpperCase();
    if ((holdingId == null || holdingId.isEmpty) && symbol.isEmpty) {
      return 'Enter a ticker';
    }

    InvestmentHolding? holding =
        holdingId == null ? null : holdingById(holdingId);
    if (holding == null && symbol.isNotEmpty) {
      for (final h in holdings) {
        if (h.ticker == symbol &&
            h.ownerProfileId == settings.activeProfileId) {
          holding = h;
          break;
        }
      }
    }

    var created = false;
    if (holding == null) {
      holding = InvestmentHolding.create(
        ticker: symbol,
        displayName: displayName.trim().isEmpty ? symbol : displayName.trim(),
        shares: 0,
        averageCostPerShare: 0,
        currencyCode: currencyCode,
        ownerProfileId: settings.activeProfileId,
        visibility: visibility,
        accountId: accountId,
        includeInNetWorth: includeInNetWorth,
      );
      created = true;
    }

    final tx = ShareTransaction.create(
      holdingId: holding.id,
      type: type,
      date: date,
      shares: shares,
      pricePerShare: pricePerShare,
      amount: amount,
      fee: fee,
      notes: notes,
    );
    if (created) holdings = [...holdings, holding];
    final error = await addShareTransaction(tx);
    if (error != null && created) {
      holdings = holdings.where((h) => h.id != holding!.id).toList();
    }
    return error;
  }

  Future<void> setFinnhubToken(String? token) async {
    final trimmed = token?.trim();
    finnhubToken = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    await _store.saveFinnhubToken(finnhubToken);
    notifyListeners();
    if (holdings.isNotEmpty) {
      await refreshQuotes(force: true);
    }
  }

  Future<void> setAlphaVantageToken(String? token) async {
    final trimmed = token?.trim();
    alphaVantageToken = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    await _store.saveAlphaVantageToken(alphaVantageToken);
    notifyListeners();
    if (holdings.isNotEmpty) {
      await refreshQuotes(force: true);
    }
  }

  Future<void> setTwelveDataToken(String? token) async {
    final trimmed = token?.trim();
    twelveDataToken = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    await _store.saveTwelveDataToken(twelveDataToken);
    notifyListeners();
    if (holdings.isNotEmpty) {
      await refreshQuotes(force: true);
    }
  }

  Future<List<TickerSearchResult>> searchTickers(String query) async {
    try {
      return await _quoteClient.search(query);
    } catch (_) {
      return const [];
    }
  }

  Future<void> refreshQuotes({
    Iterable<String>? symbols,
    QuoteHistoryRange range = QuoteHistoryRange.oneMonth,
    bool force = false,
  }) async {
    final tickers = (symbols ?? holdings.map((h) => h.ticker))
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    if (tickers.isEmpty) return;

    quotesRefreshing = true;
    quotesError = null;
    notifyListeners();

    var fetched = 0;
    var keptFresh = 0;
    String? lastSource;
    Object? lastError;
    final failures = <String>[];
    try {
      for (var i = 0; i < tickers.length; i++) {
        final ticker = tickers[i];
        final cached = quotes[ticker];
        if (!force && cached != null && _localHistoryReusable(cached)) {
          lastSource = cached.source;
          keptFresh++;
          continue;
        }
        try {
          final bundle = await _quoteClient.fetchChart(
            ticker,
            range: range.lookback >= QuoteHistoryRange.oneYear.lookback
                ? range
                : QuoteHistoryRange.oneYear,
          );
          quotes = {
            ...quotes,
            ticker: mergeFetchedQuote(cached, bundle),
          };
          _ensureRateFor(bundle.quote.currency);
          lastSource = bundle.quote.source;
          fetched++;
        } catch (e) {
          // Keep going — one 403 must not abort US lots in the same book.
          failures.add(ticker);
          lastError = e;
        }
        if (i != tickers.length - 1) {
          await Future<void>.delayed(_quotePause);
        }
      }
      if (fetched > 0) {
        quotesUpdatedAt = DateTime.now().toUtc();
        quotesSource = lastSource;
        await _store.saveQuotes(quotes);
      }
      if (failures.isEmpty) {
        quotesError = null;
      } else {
        final detail =
            lastError == null ? null : QuoteUnavailable.shortMessage(lastError);
        final someOk = fetched > 0 || keptFresh > 0;
        if (someOk) {
          quotesError = [
            'Could not refresh ${failures.join(', ')} — showing last saved prices.',
            ?detail,
          ].join(' ');
        } else if (quotes.values.isNotEmpty) {
          quotesError = [
            'Could not refresh quotes — showing last saved prices.',
            ?detail,
          ].join(' ');
        } else {
          quotesError = resolveFinnhubToken(userToken: finnhubToken) == null
              ? 'Quotes unavailable. Add a free market-data key in Settings to enable live quotes.'
              : (detail ?? 'Could not refresh quotes.');
        }
      }
    } finally {
      quotesRefreshing = false;
      notifyListeners();
    }
  }

  /// Skip a network fetch when a year of daily bars is already on this
  /// device and the last bar is recent. Pull-to-refresh still refetches.
  bool _localHistoryReusable(CachedQuote cached) {
    if (PortfolioMath.previousCloseLooksLikeRangeStart(
      cached,
      cached.previousClose,
    )) {
      return false;
    }
    if (!PortfolioMath.historyCoversRange(
      cached,
      QuoteHistoryRange.oneYear,
    )) {
      final attempted =
          cached.historyFetchedAt[QuoteHistoryRange.oneYear.key];
      if (attempted == null) return false;
      return DateTime.now().toUtc().difference(attempted.toUtc()) <
          const Duration(hours: 12);
    }
    return PortfolioMath.historyIsCurrent(cached, QuoteHistoryRange.oneYear);
  }

  CsvFullExportResult exportFullCsv({DateTime? exportedAt}) {
    return CsvDataExchange.exportSnapshot(
      snapshot,
      exportedAt: exportedAt,
    );
  }

  Future<void> replaceSnapshot(FinanceSnapshot next) async {
    _hydrate(next);
    _ensureSupportedCurrencies();
    await _persist();
    notifyListeners();
  }

  Future<CsvFullImportResult> importFullCsv(String csvBody) async {
    final result = CsvDataExchange.importSnapshot(csvBody);
    await replaceSnapshot(result.snapshot);
    return result;
  }

  /// Auto-detects full multi-section export, Yahoo Finance lots, or
  /// bank-style transaction CSV.
  Future<CsvImportOutcome> importCsv(
    String csvBody, {
    bool refreshQuotesAfter = true,
  }) async {
    if (CsvDataExchange.looksLikeFullExport(csvBody)) {
      final full = await importFullCsv(csvBody);
      return CsvImportOutcome.full(full);
    }

    if (YahooLotsCsv.looksLike(csvBody)) {
      final lots = await importYahooLots(
        csvBody,
        refreshQuotesAfter: refreshQuotesAfter,
      );
      return CsvImportOutcome.yahooLots(lots);
    }

    final result = CsvImportService.parse(
      csvBody: csvBody,
      accounts: accounts,
      categories: categories,
      ownerProfileId: settings.activeProfileId,
      defaultCurrency: settings.mainCurrency,
    );
    if (result.transactions.isNotEmpty) {
      transactions = [...result.transactions, ...transactions]
        ..sort((a, b) => b.date.compareTo(a.date));
      await _persist();
    }
    return CsvImportOutcome.transactions(result);
  }

  /// Merges Yahoo Finance lots CSV into the share ledger. Duplicates
  /// (same symbol + trade date + type + qty + price + commission) are skipped.
  Future<YahooLotsImportResult> importYahooLots(
    String csvBody, {
    bool refreshQuotesAfter = true,
  }) async {
    final parsed = YahooLotsCsv.parse(csvBody);
    if (parsed.lots.isEmpty) {
      return YahooLotsImportResult(
        imported: 0,
        skippedDuplicates: 0,
        skippedRows: parsed.skippedRows,
        createdHoldings: 0,
        errors: parsed.errors,
      );
    }

    final fingerprints = <String>{};
    for (final t in shareTransactions) {
      fingerprints.add(t.id);
      final holding = holdingById(t.holdingId);
      if (holding == null) continue;
      fingerprints.add(
        YahooLotsCsv.fingerprint(
          symbol: holding.ticker,
          date: t.date,
          type: t.type,
          shares: t.shares,
          price: t.pricePerShare,
          fee: t.fee,
        ),
      );
    }

    var nextHoldings = [...holdings];
    var nextTxs = [...shareTransactions];
    var createdHoldings = 0;
    var skippedDuplicates = 0;
    var skippedInvalid = 0;
    final errors = [...parsed.errors];
    final imported = <ShareTransaction>[];

    InvestmentHolding? existingHolding(String symbol) {
      for (final h in nextHoldings) {
        if (h.ticker.toUpperCase() == symbol) return h;
      }
      return null;
    }

    for (final lot in parsed.lots) {
      if (fingerprints.contains(lot.fingerprint) ||
          fingerprints.contains(lot.id)) {
        skippedDuplicates++;
        continue;
      }
      var created = false;
      var holding = existingHolding(lot.symbol);
      if (holding == null) {
        holding = InvestmentHolding.create(
          ticker: lot.symbol,
          displayName: lot.symbol,
          shares: 0,
          averageCostPerShare: 0,
          currencyCode: YahooLotsCsv.currencyForSymbol(
            lot.symbol,
            settings.mainCurrency,
          ),
          ownerProfileId: settings.activeProfileId,
          visibility: VisibilityScope.shared,
        );
        created = true;
      }
      final tx = ShareTransaction(
        id: lot.id,
        holdingId: holding.id,
        type: lot.type,
        date: lot.date,
        shares: lot.shares,
        pricePerShare: lot.pricePerShare,
        fee: lot.fee,
        notes: lot.comment,
      );
      final candidate = [tx, ...nextTxs];
      final error = PortfolioMath.validateShareLedger(
        holding: holding,
        transactions: candidate,
      );
      if (error != null) {
        skippedInvalid++;
        errors.add('Row ${lot.sourceRow} (${lot.symbol}): $error');
        continue;
      }
      if (created) {
        nextHoldings = [...nextHoldings, holding];
        createdHoldings++;
        _ensureRateFor(holding.currencyCode);
      }
      nextTxs = candidate;
      imported.add(tx);
      fingerprints
        ..add(lot.fingerprint)
        ..add(lot.id);
    }

    holdings = nextHoldings;
    shareTransactions = nextTxs..sort((a, b) => b.date.compareTo(a.date));
    _syncHoldingsFromLedger();
    if (imported.isNotEmpty) {
      await _persist();
      if (refreshQuotesAfter) {
        unawaited(
          refreshQuotes(
            symbols:
                {for (final t in imported) holdingById(t.holdingId)?.ticker}
                    .whereType<String>(),
          ),
        );
      }
    }

    return YahooLotsImportResult(
      imported: imported.length,
      skippedDuplicates: skippedDuplicates,
      skippedRows: parsed.skippedRows + skippedInvalid,
      createdHoldings: createdHoldings,
      errors: errors,
    );
  }

  List<Account> get visibleAccounts => MoneyMath.filterVisible(
        items: accounts.where((a) => !a.archived),
        visibilityOf: (a) => a.visibility,
        ownerOf: (a) => a.ownerProfileId,
        activeProfileId: settings.activeProfileId,
        showShared: settings.showShared,
        showPrivate: settings.showPrivate,
      ).toList();

  List<MoneyTransaction> get visibleTransactions => MoneyMath.filterVisible(
        items: transactions,
        visibilityOf: (t) => t.visibility,
        ownerOf: (t) => t.ownerProfileId,
        activeProfileId: settings.activeProfileId,
        showShared: settings.showShared,
        showPrivate: settings.showPrivate,
      ).toList();

  List<BudgetCategory> get visibleBudgets => MoneyMath.filterVisible(
        items: budgets,
        visibilityOf: (b) => b.visibility,
        ownerOf: (b) => b.ownerProfileId,
        activeProfileId: settings.activeProfileId,
        showShared: settings.showShared,
        showPrivate: settings.showPrivate,
      ).toList();

  List<SavingsGoal> get visibleGoals => MoneyMath.filterVisible(
        items: goals,
        visibilityOf: (g) => g.visibility,
        ownerOf: (g) => g.ownerProfileId,
        activeProfileId: settings.activeProfileId,
        showShared: settings.showShared,
        showPrivate: settings.showPrivate,
      ).toList();

  List<InvestmentHolding> get visibleHoldings => MoneyMath.filterVisible(
        items: holdings,
        visibilityOf: (h) => h.visibility,
        ownerOf: (h) => h.ownerProfileId,
        activeProfileId: settings.activeProfileId,
        showShared: settings.showShared,
        showPrivate: settings.showPrivate,
      ).toList();

  List<ShareTransaction> get visibleShareTransactions {
    final ids = {for (final h in visibleHoldings) h.id};
    return [
      for (final t in shareTransactions)
        if (ids.contains(t.holdingId)) t,
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  PortfolioTotals get portfolio => PortfolioMath.summarize(
        holdings: visibleHoldings,
        quotes: quotes,
        mainCurrency: settings.mainCurrency,
        rates: rates,
        shareTransactions: shareTransactions,
      );

  double get netWorth =>
      MoneyMath.netWorthMain(
        accounts: visibleAccounts,
        transactions: visibleTransactions,
        mainCurrency: settings.mainCurrency,
        rates: rates,
        asOf: DateTime.now(),
      ) +
      PortfolioMath.includedMarketValueMain(
        holdings: visibleHoldings,
        quotes: quotes,
        mainCurrency: settings.mainCurrency,
        rates: rates,
        shareTransactions: shareTransactions,
      );

  MonthCashflow monthCashflow([DateTime? date]) {
    return MonthCashflow.compute(
      transactions: visibleTransactions,
      monthKeyValue: MoneyMath.monthKey(date ?? DateTime.now()),
      mainCurrency: settings.mainCurrency,
      rates: rates,
    );
  }

  double availableToSpend([DateTime? date]) => monthCashflow(date).net;

  @override
  void dispose() {
    _householdPushTimer?.cancel();
    _authSub?.cancel();
    super.dispose();
  }
}
