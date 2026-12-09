import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/crypto/account_ledger_key.dart';
import 'package:zentho/data/crypto/ledger_vault.dart';
import 'package:zentho/data/crypto/vault_crypto.dart';
import 'package:zentho/data/persistence/encrypting_user_cloud_store.dart';
import 'package:zentho/data/persistence/user_document_store.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/domain/models/models.dart';

import '../fakes/fake_auth_service.dart';

class MemoryDocumentStore implements UserDocumentStore {
  final docs = <String, Map<String, dynamic>>{};

  @override
  Future<void> delete(String path) async {
    docs.remove(path);
  }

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

EncryptingUserCloudStore _cloud(MemoryDocumentStore documents, LedgerVault vault) {
  return EncryptingUserCloudStore(
    documents: documents,
    vault: vault,
    accountKey: (uid) => AccountLedgerKey.derive(vault.crypto.cipher, uid),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('signed-in upload does not ask for an extra password', () async {
    SharedPreferences.setMockInitialValues({});
    final documents = MemoryDocumentStore();
    final vault = LedgerVault(
      documents: documents,
      crypto: VaultCrypto(iterations: 1000),
    );
    final cloud = _cloud(documents, vault);
    final repo = FinanceRepository(
      auth: FakeAuthService(),
      userCloud: cloud,
      ledgerVault: vault,
      refreshRatesOnInit: false,
    );
    await repo.init();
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

    await repo.signInWithGoogle();
    expect(repo.vaultNeedsSetup, isFalse);
    expect(repo.vaultNeedsUnlock, isFalse);
    expect(repo.extraPasswordEncryptionEnabled, isFalse);
    expect(documents.docs.containsKey(UserCloudPaths.vault('user-1')), isFalse);
    final stored = documents.docs[UserCloudPaths.snapshot('user-1')]!;
    final encoded = jsonEncode(stored);
    expect(stored.containsKey('ciphertext'), isTrue);
    expect(stored.containsKey('snapshot'), isFalse);
    expect(encoded.contains('Brokerage'), isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('zentho_finance_snapshot_v1'), contains('Brokerage'));

    final accountKey = await AccountLedgerKey.derive(vault.crypto.cipher, 'user-1');
    final opened = await vault.crypto.open(
      SealedPayload(
        iv: base64Decode(stored['iv'] as String),
        ciphertextAndTag: base64Decode(stored['ciphertext'] as String),
      ),
      accountKey,
    );
    expect(jsonEncode(opened), contains('Brokerage'));
  });

  test('unverified email does not upload', () async {
    SharedPreferences.setMockInitialValues({});
    final documents = MemoryDocumentStore();
    final vault = LedgerVault(
      documents: documents,
      crypto: VaultCrypto(iterations: 1000),
    );
    final repo = FinanceRepository(
      auth: FakeAuthService(),
      userCloud: EncryptingUserCloudStore(documents: documents, vault: vault),
      ledgerVault: vault,
      refreshRatesOnInit: false,
    );
    await repo.init();
    await repo.signUpWithEmail(email: 'ada@example.com', password: 'long-password');
    expect(repo.emailVerificationRequired, isTrue);
    expect(documents.docs, isEmpty);
  });

  test('legacy plaintext snapshot can still be read once', () async {
    final documents = MemoryDocumentStore();
    final vault = LedgerVault(
      documents: documents,
      crypto: VaultCrypto(iterations: 1000),
    );
    final cloud = EncryptingUserCloudStore(documents: documents, vault: vault);
    await documents.save(UserCloudPaths.snapshot('user-1'), {
      'updatedAt': '2026-01-01T00:00:00.000Z',
      'snapshot': {
        'settings': {
          'mainCurrency': 'USD',
          'activeProfileId': 'you',
          'onboardingComplete': true,
        },
        'profiles': [
          {'id': 'you', 'name': 'Ada', 'colorHex': 1},
        ],
        'accounts': const [],
        'categories': const [],
        'transactions': const [],
        'budgets': const [],
        'goals': const [],
        'rates': const [],
        'holdings': const [],
      },
    });
    final loaded = await cloud.load('user-1');
    expect(loaded?.snapshot.profiles.single.name, 'Ada');
  });
}
