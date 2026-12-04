import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/models.dart';
import '../../domain/services/household_invite.dart';
import 'vault_cipher.dart';

/// Seals a household ledger with the invite key before it is uploaded.
///
/// The invite key is not written to Firestore. A SHA-256 hash of the key is
/// stored so rules can see that an update still uses the same key, and the
/// AES key is SHA-256(salt ‖ invite key). The server sees ciphertext only.
class HouseholdSealer {
  HouseholdSealer({VaultCipher? cipher}) : _cipher = cipher ?? createVaultCipher();

  final VaultCipher _cipher;

  Future<Map<String, dynamic>> seal(HouseholdCloudDocument doc) async {
    final inviteBytes = Uint8List.fromList(utf8.encode(doc.inviteKey));
    final salt = await _cipher.randomBytes(16);
    final key = await _cipher.sha256(
      Uint8List.fromList([...salt, ...inviteBytes]),
    );
    final payload = Uint8List.fromList(
      utf8.encode(jsonEncode(doc.snapshot.toJson())),
    );
    final sealed = await _cipher.encryptAesGcm(key: key, plaintext: payload);
    final hash = await _cipher.sha256(inviteBytes);
    return {
      'v': 2,
      'kdf': 'SHA-256',
      'inviteKeyHash': base64Encode(hash),
      'updatedAt': doc.updatedAt.toUtc().toIso8601String(),
      'salt': base64Encode(salt),
      'iv': base64Encode(sealed.iv),
      'ciphertext': base64Encode(sealed.ciphertextAndTag),
    };
  }

  Future<HouseholdCloudDocument> open(
    Map<String, dynamic> json, {
    required String inviteKey,
  }) async {
    final legacy = json['snapshot'];
    if (legacy is Map) {
      final doc = HouseholdCloudDocument.fromJson(json);
      if (doc.inviteKey != inviteKey) {
        throw StateError('Invite key does not match this household');
      }
      return doc;
    }

    final ciphertext = json['ciphertext'];
    final iv = json['iv'];
    final salt = json['salt'];
    final hash = json['inviteKeyHash'];
    if (ciphertext is! String ||
        iv is! String ||
        salt is! String ||
        hash is! String) {
      throw StateError('Household cloud document is unreadable');
    }
    final inviteBytes = Uint8List.fromList(utf8.encode(inviteKey));
    final expected = base64Encode(await _cipher.sha256(inviteBytes));
    if (expected != hash) {
      throw StateError('Invite key does not match this household');
    }
    final saltBytes = base64Decode(salt);
    final key = await _cipher.sha256(
      Uint8List.fromList([...saltBytes, ...inviteBytes]),
    );
    final clear = await _cipher.decryptAesGcm(
      key: key,
      iv: base64Decode(iv),
      ciphertextAndTag: base64Decode(ciphertext),
    );
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map) {
      throw StateError('Household cloud document is unreadable');
    }
    final updatedRaw = json['updatedAt'] as String?;
    final updatedAt = updatedRaw == null
        ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : DateTime.parse(updatedRaw).toUtc();
    return HouseholdCloudDocument(
      version: (json['v'] as num?)?.toInt() ?? 2,
      inviteKey: inviteKey,
      updatedAt: updatedAt,
      snapshot: FinanceSnapshot.fromJson(
        {
          for (final entry in decoded.entries) entry.key.toString(): entry.value,
        },
      ),
    );
  }
}
