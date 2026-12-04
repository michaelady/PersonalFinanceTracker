import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/data/crypto/vault_cipher.dart';
import 'package:zentho/data/crypto/vault_cipher_dart.dart';
import 'package:zentho/data/crypto/vault_crypto.dart';

void main() {
  test('PBKDF2 and AES-GCM match a Web Crypto vector', () async {
    final cipher = DartVaultCipher();
    final salt = Uint8List.fromList(List<int>.generate(16, (i) => i));
    final iv = Uint8List.fromList(List<int>.generate(12, (i) => i + 16));
    final key = await cipher.pbkdf2Sha256(
      password: 'correct horse',
      salt: salt,
      iterations: 1000,
    );
    expect(base64Encode(key), 'yRTMTwbMbo9G0VfjobWqerzuuxe7BETNTErBbKKumGQ=');

    final sealed = await cipher.encryptAesGcm(
      key: key,
      plaintext: Uint8List.fromList(utf8.encode('accounts-and-transactions')),
      iv: iv,
    );
    expect(
      base64Encode(sealed.ciphertextAndTag),
      'n3ywAOVNpqi+gkXFp9wrgRZh2dy275gjIlapl4L2x6TziVCogxL+JaA=',
    );

    final clear = await cipher.decryptAesGcm(
      key: key,
      iv: iv,
      ciphertextAndTag: sealed.ciphertextAndTag,
    );
    expect(utf8.decode(clear), 'accounts-and-transactions');
  });

  test('passphrase round trip and recovery key open the same ledger', () async {
    final crypto = VaultCrypto(iterations: 1000);
    const passphrase = 'correct horse battery';
    final created = await crypto.create(passphrase);
    final ledger = {
      'accounts': [
        {'name': 'Checking', 'openingBalance': 250},
      ],
      'transactions': [
        {'note': 'Rent', 'amount': 900},
      ],
      'holdings': [
        {'ticker': 'VWCE'},
      ],
    };

    final sealed = await crypto.seal(ledger, created.dek);
    final encoded = jsonEncode(sealed.toFields(updatedAt: '2026-12-02T00:00:00Z'));
    expect(encoded.contains('Checking'), isFalse);
    expect(encoded.contains('Rent'), isFalse);
    expect(encoded.contains('VWCE'), isFalse);
    expect(encoded.contains(passphrase), isFalse);
    expect(encoded.contains(created.recoveryKey), isFalse);

    final opened = await crypto.open(sealed, created.dek);
    expect(opened, ledger);

    final fromPassphrase = await crypto.unlock(created.record, passphrase);
    expect(await crypto.open(sealed, fromPassphrase), ledger);

    final fromRecovery = await crypto.unlockWithRecoveryKey(
      created.record,
      created.recoveryKey,
    );
    expect(await crypto.open(sealed, fromRecovery), ledger);

    final exported = await crypto.exportRecoveryKey(created.record, fromPassphrase);
    expect(exported, created.recoveryKey);

    expect(
      crypto.unlock(created.record, 'wrong passphrase'),
      throwsA(isA<VaultCryptoException>()),
    );
  });

  test('production KDF uses at least 600000 PBKDF2 iterations', () {
    expect(
      VaultCrypto.productionIterations,
      greaterThanOrEqualTo(600000),
    );
    expect(VaultCrypto.kdfName, 'PBKDF2-SHA256');
  });

  test('vault record stores wraps, not the passphrase or recovery key', () async {
    final crypto = VaultCrypto(iterations: 1000);
    final created = await crypto.create('a long passphrase');
    final stored = jsonEncode(created.record.toMap());
    expect(stored.contains('a long passphrase'), isFalse);
    expect(stored.contains(created.recoveryKey), isFalse);
    expect(created.record.toMap().containsKey('wrappedDek'), isTrue);
    expect(created.record.toMap().containsKey('passphrase'), isFalse);
  });
}
