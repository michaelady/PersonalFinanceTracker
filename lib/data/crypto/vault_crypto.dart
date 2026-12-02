import 'dart:convert';
import 'dart:typed_data';

import 'vault_cipher.dart';

/// Envelope encryption for one person's ledger.
///
/// A random data key (DEK) encrypts the ledger. The DEK is wrapped by a key
/// derived from the passphrase (PBKDF2-HMAC-SHA256) and, separately, by a
/// random recovery key. Firestore only stores salt, IVs, and ciphertext.
class VaultCrypto {
  VaultCrypto({VaultCipher? cipher, this.iterations = productionIterations})
      : cipher = cipher ?? createVaultCipher();

  /// OWASP-recommended PBKDF2-HMAC-SHA256 work factor. Stored with the vault
  /// so a future increase can still open older wraps.
  static const productionIterations = 600000;

  static const kdfName = 'PBKDF2-SHA256';
  static const recoveryPrefix = 'zentho-recovery-v1.';

  final VaultCipher cipher;
  final int iterations;

  Future<VaultCreated> create(String passphrase) async {
    _requirePassphrase(passphrase);
    final salt = await cipher.randomBytes(16);
    final kek = await cipher.pbkdf2Sha256(
      password: passphrase,
      salt: salt,
      iterations: iterations,
    );
    final dek = await cipher.randomBytes(32);
    final recoveryRaw = await cipher.randomBytes(32);
    final recoveryKey = formatRecoveryKey(recoveryRaw);
    final wrapped = await cipher.encryptAesGcm(key: kek, plaintext: dek);
    final recoveryWrapped = await cipher.encryptAesGcm(
      key: recoveryRaw,
      plaintext: dek,
    );
    final encryptedRecovery = await cipher.encryptAesGcm(
      key: dek,
      plaintext: Uint8List.fromList(utf8.encode(recoveryKey)),
    );
    final record = VaultRecord(
      kdf: kdfName,
      iterations: iterations,
      salt: salt,
      wrapIv: wrapped.iv,
      wrappedDek: wrapped.ciphertextAndTag,
      recoveryWrapIv: recoveryWrapped.iv,
      recoveryWrappedDek: recoveryWrapped.ciphertextAndTag,
      recoveryKeyIv: encryptedRecovery.iv,
      encryptedRecoveryKey: encryptedRecovery.ciphertextAndTag,
    );
    return VaultCreated(record: record, dek: dek, recoveryKey: recoveryKey);
  }

  Future<Uint8List> unlock(VaultRecord record, String passphrase) async {
    final kek = await cipher.pbkdf2Sha256(
      password: passphrase,
      salt: record.salt,
      iterations: record.iterations,
    );
    return cipher.decryptAesGcm(
      key: kek,
      iv: record.wrapIv,
      ciphertextAndTag: record.wrappedDek,
    );
  }

  Future<Uint8List> unlockWithRecoveryKey(
    VaultRecord record,
    String recoveryKey,
  ) {
    final raw = parseRecoveryKey(recoveryKey);
    return cipher.decryptAesGcm(
      key: raw,
      iv: record.recoveryWrapIv,
      ciphertextAndTag: record.recoveryWrappedDek,
    );
  }

  Future<String> exportRecoveryKey(VaultRecord record, Uint8List dek) async {
    final clear = await cipher.decryptAesGcm(
      key: dek,
      iv: record.recoveryKeyIv,
      ciphertextAndTag: record.encryptedRecoveryKey,
    );
    return utf8.decode(clear);
  }

  Future<SealedPayload> seal(Map<String, dynamic> json, Uint8List dek) async {
    final sealed = await cipher.encryptAesGcm(
      key: dek,
      plaintext: Uint8List.fromList(utf8.encode(jsonEncode(json))),
    );
    return SealedPayload(
      iv: sealed.iv,
      ciphertextAndTag: sealed.ciphertextAndTag,
    );
  }

  Future<Map<String, dynamic>> open(SealedPayload payload, Uint8List dek) async {
    final clear = await cipher.decryptAesGcm(
      key: dek,
      iv: payload.iv,
      ciphertextAndTag: payload.ciphertextAndTag,
    );
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map) {
      throw const VaultCryptoException('Decrypted ledger was not a document');
    }
    return {
      for (final entry in decoded.entries) entry.key.toString(): entry.value,
    };
  }

  static void _requirePassphrase(String passphrase) {
    if (passphrase.trim().length < 8) {
      throw const VaultCryptoException(
        'Use a passphrase of at least 8 characters. Zentho cannot reset it.',
      );
    }
  }

  static String formatRecoveryKey(Uint8List raw) {
    if (raw.length != 32) {
      throw const VaultCryptoException('Recovery key must be 32 bytes');
    }
    final body = base64Url.encode(raw).replaceAll('=', '');
    return '$recoveryPrefix$body';
  }

  static Uint8List parseRecoveryKey(String input) {
    var text = input.trim().replaceAll(RegExp(r'\s+'), '');
    if (text.startsWith(recoveryPrefix)) {
      text = text.substring(recoveryPrefix.length);
    }
    try {
      final pad = (4 - text.length % 4) % 4;
      final bytes = base64Url.decode(text + ('=' * pad));
      if (bytes.length != 32) {
        throw const VaultCryptoException('Recovery key is not valid');
      }
      return Uint8List.fromList(bytes);
    } on VaultCryptoException {
      rethrow;
    } catch (_) {
      throw const VaultCryptoException('Recovery key is not valid');
    }
  }
}

class VaultCreated {
  const VaultCreated({
    required this.record,
    required this.dek,
    required this.recoveryKey,
  });

  final VaultRecord record;
  final Uint8List dek;
  final String recoveryKey;
}

class SealedPayload {
  const SealedPayload({required this.iv, required this.ciphertextAndTag});

  final Uint8List iv;
  final Uint8List ciphertextAndTag;

  Map<String, dynamic> toFields({required Object updatedAt}) => {
        'cryptoVersion': 1,
        'iv': base64Encode(iv),
        'ciphertext': base64Encode(ciphertextAndTag),
        'updatedAt': updatedAt,
      };

  static SealedPayload? tryParse(Map<String, dynamic> fields) {
    final iv = fields['iv'];
    final ciphertext = fields['ciphertext'];
    if (iv is! String || ciphertext is! String) return null;
    try {
      return SealedPayload(
        iv: base64Decode(iv),
        ciphertextAndTag: base64Decode(ciphertext),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Wrapped keys stored at `users/{uid}/vault/keys`. No passphrase, DEK, or
/// recovery key is stored in the clear.
class VaultRecord {
  const VaultRecord({
    required this.kdf,
    required this.iterations,
    required this.salt,
    required this.wrapIv,
    required this.wrappedDek,
    required this.recoveryWrapIv,
    required this.recoveryWrappedDek,
    required this.recoveryKeyIv,
    required this.encryptedRecoveryKey,
    this.version = 1,
  });

  final int version;
  final String kdf;
  final int iterations;
  final Uint8List salt;
  final Uint8List wrapIv;
  final Uint8List wrappedDek;
  final Uint8List recoveryWrapIv;
  final Uint8List recoveryWrappedDek;
  final Uint8List recoveryKeyIv;
  final Uint8List encryptedRecoveryKey;

  Map<String, dynamic> toMap() => {
        'version': version,
        'kdf': kdf,
        'iterations': iterations,
        'salt': base64Encode(salt),
        'wrapIv': base64Encode(wrapIv),
        'wrappedDek': base64Encode(wrappedDek),
        'recoveryWrapIv': base64Encode(recoveryWrapIv),
        'recoveryWrappedDek': base64Encode(recoveryWrappedDek),
        'recoveryKeyIv': base64Encode(recoveryKeyIv),
        'encryptedRecoveryKey': base64Encode(encryptedRecoveryKey),
      };

  factory VaultRecord.fromMap(Map<String, dynamic> json) {
    Uint8List bytes(String key) => base64Decode(json[key] as String);
    return VaultRecord(
      version: (json['version'] as num?)?.toInt() ?? 1,
      kdf: json['kdf'] as String? ?? VaultCrypto.kdfName,
      iterations: (json['iterations'] as num?)?.toInt() ??
          VaultCrypto.productionIterations,
      salt: bytes('salt'),
      wrapIv: bytes('wrapIv'),
      wrappedDek: bytes('wrappedDek'),
      recoveryWrapIv: bytes('recoveryWrapIv'),
      recoveryWrappedDek: bytes('recoveryWrappedDek'),
      recoveryKeyIv: bytes('recoveryKeyIv'),
      encryptedRecoveryKey: bytes('encryptedRecoveryKey'),
    );
  }
}
