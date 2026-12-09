import 'dart:convert';
import 'dart:typed_data';

import '../../domain/models/models.dart';
import 'vault_cipher.dart';
import 'vault_crypto.dart';

/// Extra-password envelope for the on-device ledger.
///
/// The plaintext snapshot is removed only after this blob round-trips.
/// Turning the feature off writes that plaintext back before this blob is deleted.
class LocalLedgerSeal {
  const LocalLedgerSeal({
    required this.snapshot,
    required this.record,
    required this.dek,
    required this.recoveryKey,
    required this.updatedAt,
  });

  final FinanceSnapshot snapshot;
  final VaultRecord record;
  final Uint8List dek;
  final String recoveryKey;
  final DateTime updatedAt;

  static Future<Map<String, dynamic>> pack({
    required VaultCrypto crypto,
    required VaultRecord record,
    required Uint8List dek,
    required FinanceSnapshot snapshot,
    required DateTime updatedAt,
  }) async {
    final payload = await crypto.seal(snapshot.toJson(), dek);
    return {
      'vault': record.toMap(),
      'iv': base64Encode(payload.iv),
      'ciphertext': base64Encode(payload.ciphertextAndTag),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static Future<LocalLedgerSeal> open({
    required VaultCrypto crypto,
    required Map<String, dynamic> stored,
    required String passphrase,
  }) async {
    final vaultRaw = stored['vault'];
    if (vaultRaw is! Map) {
      throw const VaultCryptoException('Encrypted ledger is missing its key wrap.');
    }
    final record = VaultRecord.fromMap(
      Map<String, dynamic>.from(vaultRaw),
    );
    final dek = await crypto.unlock(record, passphrase);
    final iv = stored['iv'];
    final ciphertext = stored['ciphertext'];
    if (iv is! String || ciphertext is! String) {
      throw const VaultCryptoException('Encrypted ledger is incomplete.');
    }
    final json = await crypto.open(
      SealedPayload(
        iv: base64Decode(iv),
        ciphertextAndTag: base64Decode(ciphertext),
      ),
      dek,
    );
    final recovery = await crypto.exportRecoveryKey(record, dek);
    final updatedRaw = stored['updatedAt'];
    final updatedAt = updatedRaw is String
        ? DateTime.tryParse(updatedRaw)?.toUtc() ?? DateTime.now().toUtc()
        : DateTime.now().toUtc();
    return LocalLedgerSeal(
      snapshot: FinanceSnapshot.fromJson(json),
      record: record,
      dek: dek,
      recoveryKey: recovery,
      updatedAt: updatedAt,
    );
  }
}
