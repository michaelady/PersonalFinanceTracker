import '../../domain/models/models.dart';
import '../crypto/ledger_vault.dart';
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
  }) : _documents = documents, // ignore: prefer_initializing_formals
       _vault = vault; // ignore: prefer_initializing_formals

  final UserDocumentStore _documents;
  final LedgerVault _vault;

  @override
  Future<CloudSnapshotDocument?> load(String uid) async {
    final fields = await _documents.load(UserCloudPaths.snapshot(uid));
    if (fields == null || fields.isEmpty) return null;
    final updatedAt = _updatedAt(fields['updatedAt']);
    final sealed = SealedPayload.tryParse(fields);
    if (sealed != null && fields['ciphertext'] is String) {
      final dek = _vault.dek;
      if (dek == null) {
        throw StateError('Vault is locked');
      }
      final json = await _vault.crypto.open(sealed, dek);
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
    final dek = _vault.dek;
    if (dek == null) {
      throw StateError('Vault is locked');
    }
    final sealed = await _vault.crypto.seal(snapshot.toJson(), dek);
    await _documents.save(
      UserCloudPaths.snapshot(uid),
      sealed.toFields(updatedAt: updatedAt.toUtc().toIso8601String()),
    );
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
