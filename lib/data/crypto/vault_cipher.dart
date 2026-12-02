import 'dart:typed_data';

import 'vault_cipher_factory.dart'
    if (dart.library.js_interop) 'vault_cipher_factory_web.dart' as platform;

/// AES-GCM seal. [ciphertextAndTag] is ciphertext followed by the 16-byte tag,
/// which is the layout Web Crypto's AES-GCM returns.
class AesGcmSeal {
  const AesGcmSeal({required this.iv, required this.ciphertextAndTag});

  final Uint8List iv;
  final Uint8List ciphertextAndTag;
}

/// PBKDF2-HMAC-SHA256 and AES-GCM.
///
/// Web builds call SubtleCrypto. Android, Windows, and tests use a
/// spec-compatible implementation so a vault sealed on one can be opened
/// on the other. Parameters are fixed: SHA-256, 256-bit key, 12-byte IV,
/// 128-bit tag.
abstract class VaultCipher {
  Future<Uint8List> randomBytes(int length);

  Future<Uint8List> sha256(Uint8List data);

  Future<Uint8List> pbkdf2Sha256({
    required String password,
    required Uint8List salt,
    required int iterations,
    int bits = 256,
  });

  Future<AesGcmSeal> encryptAesGcm({
    required Uint8List key,
    required Uint8List plaintext,
    Uint8List? iv,
  });

  Future<Uint8List> decryptAesGcm({
    required Uint8List key,
    required Uint8List iv,
    required Uint8List ciphertextAndTag,
  });
}

VaultCipher createVaultCipher() => platform.createVaultCipher();

class VaultCryptoException implements Exception {
  const VaultCryptoException(this.message);

  final String message;

  @override
  String toString() => message;
}
