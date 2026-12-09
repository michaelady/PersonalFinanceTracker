import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/auth/auth_service.dart';
import 'package:zentho/data/crypto/account_ledger_key.dart';
import 'package:zentho/data/crypto/ledger_vault.dart';
import 'package:zentho/data/crypto/local_ledger_seal.dart';
import 'package:zentho/data/crypto/vault_cipher.dart';
import 'package:zentho/data/crypto/vault_crypto.dart';
import 'package:zentho/data/persistence/encrypting_user_cloud_store.dart';
import 'package:zentho/data/persistence/local_store.dart';
import 'package:zentho/data/persistence/user_document_store.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/domain/models/models.dart';

import '../fakes/fake_auth_service.dart';

class _Docs implements UserDocumentStore {
  final docs = <String, Map<String, dynamic>>{};

  @override
  Future<void> delete(String path) async => docs.remove(path);

  @override
  Future<Map<String, dynamic>?> load(String path) async {
    final doc = docs[path];
    if (doc == null) return null;
    return jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
  }

  @override
  Future<void> save(String path, Map<String, dynamic> fields) async {
    docs[path] = jsonDecode(jsonEncode(fields)) as Map<String, dynamic>;
  }
}

Future<FinanceRepository> _repo(_Docs documents, {FakeAuthService? auth}) {
  final vault = LedgerVault(
    documents: documents,
    crypto: VaultCrypto(iterations: 1000),
  );
  final cloud = EncryptingUserCloudStore(
    documents: documents,
    vault: vault,
    accountKey: (uid) => AccountLedgerKey.derive(vault.crypto.cipher, uid),
  );
  return _ready(
    FinanceRepository(
      auth: auth ?? FakeAuthService(),
      userCloud: cloud,
      ledgerVault: vault,
      refreshRatesOnInit: false,
    ),
  );
}

Future<FinanceRepository> _ready(FinanceRepository repo) async {
  await repo.init();
  return repo;
}

Future<void> _addBrokerage(FinanceRepository repo) async {
  final you = repo.profiles.first;
  await repo.addAccount(
    Account.create(
      name: 'Brokerage',
      type: AccountType.investment,
      currencyCode: 'USD',
      ownerProfileId: you.id,
      visibility: VisibilityScope.private,
      openingBalance: 10,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fresh install leaves extra password encryption off', () async {
    SharedPreferences.setMockInitialValues({});
    final documents = _Docs();
    final repo = await _repo(documents);
    expect(repo.extraPasswordEncryptionEnabled, isFalse);
    expect(repo.localLedgerLocked, isFalse);
    expect(repo.vaultNeedsSetup, isFalse);

    await _addBrokerage(repo);
    await repo.signInWithGoogle();

    expect(repo.extraPasswordEncryptionEnabled, isFalse);
    expect(repo.vaultNeedsUnlock, isFalse);
    expect(repo.accountSyncMessage, isNot(contains('passphrase')));
    expect(repo.accountSyncMessage, isNot(contains('extra password')));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(LocalStore.extraPasswordEnabledKey), isNot(true));
    expect(prefs.getString(LocalStore.sealedSnapshotKey), isNull);
    expect(prefs.getString('zentho_finance_snapshot_v1'), contains('Brokerage'));
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isFalse);
    expect(
      documents.docs[UserCloudPaths.snapshot('user-1')]!.containsKey('ciphertext'),
      isTrue,
    );
  });

  test('enable seals local data and the online copy, disable restores both', () async {
    SharedPreferences.setMockInitialValues({});
    final documents = _Docs();
    final repo = await _repo(documents);
    await _addBrokerage(repo);
    await repo.signInWithGoogle();

    final recovery = await repo.enableExtraPasswordEncryption('horse battery staple');
    expect(recovery, startsWith('zentho-recovery-v1.'));
    expect(repo.extraPasswordEncryptionEnabled, isTrue);
    expect(repo.accounts.single.name, 'Brokerage');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('zentho_finance_snapshot_v1'), isNull);
    final sealedRaw = prefs.getString(LocalStore.sealedSnapshotKey)!;
    expect(sealedRaw.contains('Brokerage'), isFalse);
    expect(sealedRaw.contains('horse battery staple'), isFalse);

    final stored = documents.docs[UserCloudPaths.snapshot('user-1')]!;
    expect(jsonEncode(stored).contains('Brokerage'), isFalse);
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isTrue);
    final accountKey = await AccountLedgerKey.derive(
      VaultCrypto(iterations: 1000).cipher,
      'user-1',
    );
    expect(
      () => VaultCrypto(iterations: 1000).open(
        SealedPayload(
          iv: base64Decode(stored['iv'] as String),
          ciphertextAndTag: base64Decode(stored['ciphertext'] as String),
        ),
        accountKey,
      ),
      throwsA(isA<VaultCryptoException>()),
    );

    await expectLater(
      repo.disableExtraPasswordEncryption('wrong password'),
      throwsA(isA<SignInException>()),
    );
    expect(repo.extraPasswordEncryptionEnabled, isTrue);
    expect(prefs.getString(LocalStore.sealedSnapshotKey), isNotNull);
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isTrue);
    expect(repo.accounts.single.name, 'Brokerage');

    await repo.disableExtraPasswordEncryption('horse battery staple');
    expect(repo.extraPasswordEncryptionEnabled, isFalse);
    expect(repo.accounts.single.name, 'Brokerage');
    expect(prefs.getString(LocalStore.sealedSnapshotKey), isNull);
    expect(prefs.getString('zentho_finance_snapshot_v1'), contains('Brokerage'));
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isFalse);

    final plainCloud = documents.docs[UserCloudPaths.snapshot('user-1')]!;
    final opened = await VaultCrypto(iterations: 1000).open(
      SealedPayload(
        iv: base64Decode(plainCloud['iv'] as String),
        ciphertextAndTag: base64Decode(plainCloud['ciphertext'] as String),
      ),
      accountKey,
    );
    expect(jsonEncode(opened), contains('Brokerage'));
  });

  test('existing encrypted cloud user stays enabled and keeps the ledger', () async {
    final documents = _Docs();
    final crypto = VaultCrypto(iterations: 1000);
    final created = await crypto.create('correct horse battery');
    final snapshot = FinanceSnapshot(
      settings: const AppSettings(
        mainCurrency: 'CHF',
        activeProfileId: 'you',
        onboardingComplete: true,
      ),
      profiles: [
        HouseholdProfile(id: 'you', name: 'Adrian', colorHex: 1),
      ],
      accounts: [
        Account(
          id: 'acc',
          name: 'Checking',
          type: AccountType.checking,
          currencyCode: 'CHF',
          ownerProfileId: 'you',
          visibility: VisibilityScope.shared,
          openingBalance: 48206.42,
          archived: false,
        ),
      ],
      categories: const [],
      transactions: const [],
      budgets: const [],
      goals: const [],
      rates: const [CurrencyRate(code: 'CHF', rateToMain: 1)],
      holdings: const [],
    );
    final sealed = await crypto.seal(snapshot.toJson(), created.dek);
    await documents.save(
      UserCloudPaths.snapshot('user-1'),
      sealed.toFields(updatedAt: '2026-12-09T00:00:00.000Z'),
    );
    await documents.save(UserCloudPaths.vault('user-1'), created.record.toMap());

    SharedPreferences.setMockInitialValues({});
    final repo = await _repo(documents);
    expect(repo.accounts, isEmpty);

    await repo.signInWithGoogle();
    expect(repo.extraPasswordEncryptionEnabled, isTrue);
    expect(repo.vaultNeedsUnlock, isTrue);
    expect(repo.accounts.where((a) => a.name == 'Checking'), isEmpty);
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isTrue);
    expect(
      documents.docs[UserCloudPaths.snapshot('user-1')]!['ciphertext'],
      sealed.toFields(updatedAt: '2026-12-09T00:00:00.000Z')['ciphertext'],
    );

    await repo.unlockSyncPassphrase('correct horse battery');
    expect(repo.accounts.single.name, 'Checking');
    expect(repo.accounts.single.openingBalance, closeTo(48206.42, 0.01));
    expect(repo.extraPasswordEncryptionEnabled, isTrue);
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isTrue);
  });

  test('sealed local ledger without a flag stays on and ignores plaintext', () async {
    final crypto = VaultCrypto(iterations: 1000);
    final real = FinanceSnapshot(
      settings: const AppSettings(
        mainCurrency: 'USD',
        activeProfileId: 'you',
        onboardingComplete: true,
      ),
      profiles: [
        HouseholdProfile(id: 'you', name: 'Ada', colorHex: 1),
      ],
      accounts: [
        Account(
          id: 'acc',
          name: 'Sealed checking',
          type: AccountType.checking,
          currencyCode: 'USD',
          ownerProfileId: 'you',
          visibility: VisibilityScope.shared,
          openingBalance: 20,
          archived: false,
        ),
      ],
      categories: const [],
      transactions: const [],
      budgets: const [],
      goals: const [],
      rates: const [CurrencyRate(code: 'USD', rateToMain: 1)],
      holdings: const [],
    );
    final created = await crypto.create('local password');
    final packed = await LocalLedgerSeal.pack(
      crypto: crypto,
      record: created.record,
      dek: created.dek,
      snapshot: real,
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    final decoy = FinanceSnapshot(
      settings: real.settings,
      profiles: real.profiles,
      accounts: [
        Account(
          id: 'other',
          name: 'Plain decoy',
          type: AccountType.cash,
          currencyCode: 'USD',
          ownerProfileId: 'you',
          visibility: VisibilityScope.shared,
          openingBalance: 1,
          archived: false,
        ),
      ],
      categories: const [],
      transactions: const [],
      budgets: const [],
      goals: const [],
      rates: real.rates,
      holdings: const [],
    );
    SharedPreferences.setMockInitialValues({
      LocalStore.sealedSnapshotKey: jsonEncode(packed),
      'zentho_finance_snapshot_v1': jsonEncode(decoy.toJson()),
    });

    final repo = FinanceRepository(refreshRatesOnInit: false);
    await repo.init();
    expect(repo.localLedgerLocked, isTrue);
    expect(repo.extraPasswordEncryptionEnabled, isTrue);
    expect(repo.accounts.where((a) => a.name == 'Plain decoy'), isEmpty);

    await expectLater(
      repo.unlockLocalLedger('nope'),
      throwsA(isA<SignInException>()),
    );
    expect(repo.localLedgerLocked, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LocalStore.sealedSnapshotKey), isNotNull);

    await repo.unlockLocalLedger('local password');
    expect(repo.localLedgerLocked, isFalse);
    expect(repo.accounts.single.name, 'Sealed checking');
    expect(prefs.getString('zentho_finance_snapshot_v1'), isNull);
    expect(prefs.getString(LocalStore.sealedSnapshotKey), isNotNull);
  });
}
