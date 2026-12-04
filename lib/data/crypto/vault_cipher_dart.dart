import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'vault_cipher.dart';

/// Pure-Dart PBKDF2-HMAC-SHA256 + AES-GCM. Matches Web Crypto byte-for-byte
/// for the same salt, iteration count, and IV.
class DartVaultCipher implements VaultCipher {
  final _aes = AesGcm.with256bits();
  final _sha = Sha256();

  @override
  Future<Uint8List> randomBytes(int length) async {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  @override
  Future<Uint8List> sha256(Uint8List data) async {
    final hash = await _sha.hash(data);
    return Uint8List.fromList(hash.bytes);
  }

  @override
  Future<Uint8List> pbkdf2Sha256({
    required String password,
    required Uint8List salt,
    required int iterations,
    int bits = 256,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: bits,
    );
    final derived = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return Uint8List.fromList(await derived.extractBytes());
  }

  @override
  Future<AesGcmSeal> encryptAesGcm({
    required Uint8List key,
    required Uint8List plaintext,
    Uint8List? iv,
  }) async {
    final nonce = iv ?? await randomBytes(12);
    final box = await _aes.encrypt(
      plaintext,
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    return AesGcmSeal(
      iv: Uint8List.fromList(nonce),
      ciphertextAndTag: Uint8List.fromList([
        ...box.cipherText,
        ...box.mac.bytes,
      ]),
    );
  }

  @override
  Future<Uint8List> decryptAesGcm({
    required Uint8List key,
    required Uint8List iv,
    required Uint8List ciphertextAndTag,
  }) async {
    if (ciphertextAndTag.length < 16) {
      throw const VaultCryptoException('Ciphertext is too short');
    }
    final split = ciphertextAndTag.length - 16;
    final box = SecretBox(
      ciphertextAndTag.sublist(0, split),
      nonce: iv,
      mac: Mac(ciphertextAndTag.sublist(split)),
    );
    try {
      final clear = await _aes.decrypt(box, secretKey: SecretKey(key));
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const VaultCryptoException(
        'Could not decrypt. The passphrase or recovery key is wrong.',
      );
    }
  }
}
