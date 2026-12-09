import 'dart:typed_data';

import '../../domain/models/models.dart';
import '../crypto/ledger_vault.dart';
import '../crypto/vault_cipher.dart';
import '../crypto/vault_crypto.dart';
import 'user_cloud_store.dart';
import 'user_document_store.dart';

/// Reads and writes `users/{uid}/data/snapshot` as AES-GCM ciphertext.
///
/// A legacy document that still has a plaintext `snapshot` map is loaded once
/// so an existing account is not stranded. The next save replaces it with
/// ciphertext. Quote tokens are not part of [FinanceSnapshot] and are not
/// written here.
class EncryptingUserCloudStore implements UserCloudStore {
  EncryptingUserCloudStore({
    required UserDocumentStore documents,
    required LedgerVault vault,
    this.accountKey,
  }) : _documents = documents, // ignore: prefer_initializing_formals
       _vault = vault; // ignore: prefer_initializing_formals

  final UserDocumentStore _documents;
  final LedgerVault _vault;

  /// Used only when no extra-password wrap exists. Null while that wrap is
  /// locked, so a password-protected copy is never opened with the account key
  /// until the password has unwrapped — except the one recovery below.
  final Future<Uint8List?> Function(String uid)? accountKey;

  /// True when the last [load] opened ciphertext with the account key even
  /// though a password wrap was present. That wrap is stale; callers should
  /// delete it instead of treating the copy as password-protected.
  bool lastLoadUsedAccountKeyDespiteVault = false;

  @override
  Future<CloudSnapshotDocument?> load(String uid) async {
    lastLoadUsedAccountKeyDespiteVault = false;
    final fields = await _documents.load(UserCloudPaths.snapshot(uid));
    if (fields == null || fields.isEmpty) return null;
    final updatedAt = _updatedAt(fields['updatedAt']);
    final sealed = SealedPayload.tryParse(fields);
    if (sealed != null && fields['ciphertext'] is String) {
      final json = await _open(uid, sealed);
      return CloudSnapshotDocument(
        snapshot: FinanceSnapshot.fromJson(json),
        updatedAt: updatedAt,
      );
    }
    final legacy = fields['snapshot'];
    if (legacy is Map) {
      return CloudSnapshotDocument(
        snapshot: FinanceSnapshot.fromJson(_stringKeyMap(legacy)),
        updatedAt: updatedAt,
      );
    }
    return null;
  }

  @override
  Future<void> save(
    String uid,
    FinanceSnapshot snapshot, {
    required DateTime updatedAt,
  }) async {
    final dek = await _keyForSave(uid);
    if (dek == null) {
      throw StateError('Vault is locked');
    }
    await _saveWith(uid, snapshot, dek, updatedAt);
  }

  /// Writes ciphertext with [key] even if a password wrap is still loaded.
  /// Disable uses this to put the account key back before deleting the wrap.
  Future<void> saveWithKey(
    String uid,
    FinanceSnapshot snapshot, {
    required Uint8List key,
    required DateTime updatedAt,
  }) {
    return _saveWith(uid, snapshot, key, updatedAt);
  }

  Future<void> _saveWith(
    String uid,
    FinanceSnapshot snapshot,
    Uint8List dek,
    DateTime updatedAt,
  ) async {
    final sealed = await _vault.crypto.seal(snapshot.toJson(), dek);
    await _documents.save(
      UserCloudPaths.snapshot(uid),
      sealed.toFields(updatedAt: updatedAt.toUtc().toIso8601String()),
    );
  }

  Future<Uint8List?> _keyForSave(String uid) async {
    if (_vault.hasMeta) return _vault.dek;
    return accountKey?.call(uid);
  }

  Future<Map<String, dynamic>> _open(String uid, SealedPayload sealed) async {
    if (_vault.hasMeta) {
      final dek = _vault.dek;
      if (dek == null) {
        throw StateError('Vault is locked');
      }
      try {
        return await _vault.crypto.open(sealed, dek);
      } on VaultCryptoException {
        final account = await accountKey?.call(uid);
        if (account == null) rethrow;
        final json = await _vault.crypto.open(sealed, account);
        lastLoadUsedAccountKeyDespiteVault = true;
        return json;
      }
    }
    final account = await accountKey?.call(uid);
    if (account == null) {
      throw StateError('Vault is locked');
    }
    return _vault.crypto.open(sealed, account);
  }

  @override
  Future<void> deleteUserData(String uid) {
    return _documents.delete(UserCloudPaths.snapshot(uid));
  }

  static DateTime _updatedAt(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is String) {
      return DateTime.tryParse(value)?.toUtc() ?? DateTime.now().toUtc();
    }
    return DateTime.now().toUtc();
  }

  static Map<String, dynamic> _stringKeyMap(Map<dynamic, dynamic> input) {
    return {
      for (final entry in input.entries)
        entry.key.toString(): _convert(entry.value),
    };
  }

  static Object? _convert(Object? value) {
    if (value is Map) return _stringKeyMap(value);
    if (value is List) return [for (final item in value) _convert(item)];
    return value;
  }
}
