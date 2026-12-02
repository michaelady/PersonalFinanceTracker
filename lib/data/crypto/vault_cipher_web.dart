import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

import 'vault_cipher.dart';

/// Web Crypto (SubtleCrypto) PBKDF2-HMAC-SHA256 + AES-GCM.
class WebVaultCipher implements VaultCipher {
  SubtleCrypto get _subtle => window.crypto.subtle;

  @override
  Future<Uint8List> randomBytes(int length) async {
    final buffer = Uint8List(length);
    final view = buffer.toJS;
    window.crypto.getRandomValues(view);
    return view.toDart;
  }

  @override
  Future<Uint8List> sha256(Uint8List data) async {
    final digest = await _subtle.digest('SHA-256'.toJS, data.toJS).toDart;
    return _bytes(digest);
  }

  @override
  Future<Uint8List> pbkdf2Sha256({
    required String password,
    required Uint8List salt,
    required int iterations,
    int bits = 256,
  }) async {
    final baseKey = await _subtle
        .importKey(
          'raw',
          Uint8List.fromList(utf8.encode(password)).toJS,
          'PBKDF2'.toJS,
          false,
          <JSString>['deriveBits'.toJS].toJS,
        )
        .toDart;
    final params = {
      'name': 'PBKDF2',
      'salt': salt.toJS,
      'iterations': iterations,
      'hash': 'SHA-256',
    }.jsify()!;
    final derived = await _subtle.deriveBits(params, baseKey, bits).toDart;
    return derived.toDart.asUint8List();
  }

  @override
  Future<AesGcmSeal> encryptAesGcm({
    required Uint8List key,
    required Uint8List plaintext,
    Uint8List? iv,
  }) async {
    final nonce = iv ?? await randomBytes(12);
    final aesKey = await _importAes(key, const ['encrypt']);
    final params = {
      'name': 'AES-GCM',
      'iv': nonce.toJS,
      'tagLength': 128,
    }.jsify()!;
    final encrypted = await _subtle.encrypt(params, aesKey, plaintext.toJS).toDart;
    return AesGcmSeal(iv: nonce, ciphertextAndTag: _bytes(encrypted));
  }

  @override
  Future<Uint8List> decryptAesGcm({
    required Uint8List key,
    required Uint8List iv,
    required Uint8List ciphertextAndTag,
  }) async {
    final aesKey = await _importAes(key, const ['decrypt']);
    final params = {
      'name': 'AES-GCM',
      'iv': iv.toJS,
      'tagLength': 128,
    }.jsify()!;
    try {
      final clear = await _subtle
          .decrypt(params, aesKey, ciphertextAndTag.toJS)
          .toDart;
      return _bytes(clear);
    } catch (_) {
      throw const VaultCryptoException(
        'Could not decrypt. The passphrase or recovery key is wrong.',
      );
    }
  }

  Future<CryptoKey> _importAes(Uint8List key, List<String> usages) {
    return _subtle
        .importKey(
          'raw',
          key.toJS,
          'AES-GCM'.toJS,
          false,
          usages.map((usage) => usage.toJS).toList().toJS,
        )
        .toDart;
  }

  Uint8List _bytes(JSAny? value) {
    if (value == null) {
      throw const VaultCryptoException('Web Crypto returned an empty result');
    }
    if (value.isA<JSArrayBuffer>()) {
      return (value as JSArrayBuffer).toDart.asUint8List();
    }
    return (value as JSUint8Array).toDart;
  }
}
