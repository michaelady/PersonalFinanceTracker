import 'dart:typed_data';

import '../persistence/user_document_store.dart';
import 'vault_cipher.dart';
import 'vault_crypto.dart';

/// In-memory data key for the signed-in user. The passphrase is never stored.
class LedgerVault {
  LedgerVault({
    required UserDocumentStore documents,
    VaultCrypto? crypto,
  })  : _documents = documents, // ignore: prefer_initializing_formals
        crypto = crypto ?? VaultCrypto();

  final UserDocumentStore _documents;
  final VaultCrypto crypto;

  Uint8List? dek;
  VaultRecord? record;
  String? recoveryKey;
  bool metaLoaded = false;

  bool get isUnlocked => dek != null;

  bool get hasMeta => record != null;

  Future<void> prepare(String uid) async {
    final fields = await _documents.load(UserCloudPaths.vault(uid));
    if (fields == null || fields.isEmpty || fields['wrappedDek'] == null) {
      record = null;
    } else {
      record = VaultRecord.fromMap(fields);
    }
    metaLoaded = true;
  }

  Future<String> create(String uid, String passphrase) async {
    final created = await crypto.create(passphrase);
    record = created.record;
    dek = created.dek;
    recoveryKey = created.recoveryKey;
    metaLoaded = true;
    await _documents.save(UserCloudPaths.vault(uid), record!.toMap());
    return recoveryKey!;
  }

  Future<void> unlock(String uid, String passphrase) async {
    if (!metaLoaded || record == null) await prepare(uid);
    final current = record;
    if (current == null) {
      throw const VaultCryptoException(
        'Create a sync passphrase before unlocking.',
      );
    }
    dek = await crypto.unlock(current, passphrase);
    recoveryKey = await crypto.exportRecoveryKey(current, dek!);
  }

  Future<void> unlockWithRecoveryKey(String uid, String recoveryKey) async {
    if (!metaLoaded || record == null) await prepare(uid);
    final current = record;
    if (current == null) {
      throw const VaultCryptoException('There is no encrypted cloud ledger yet.');
    }
    dek = await crypto.unlockWithRecoveryKey(current, recoveryKey);
    this.recoveryKey = await crypto.exportRecoveryKey(current, dek!);
  }

  void lock() {
    dek = null;
    recoveryKey = null;
  }

  /// Installs a wrap created on this device (extra-password enable or unlock)
  /// so the next cloud save uses the same data key.
  void adopt({
    required VaultRecord record,
    required Uint8List dek,
    required String recoveryKey,
  }) {
    this.record = record;
    this.dek = dek;
    this.recoveryKey = recoveryKey;
    metaLoaded = true;
  }

  Future<void> persist(String uid) async {
    final current = record;
    if (current == null) return;
    await _documents.save(UserCloudPaths.vault(uid), current.toMap());
  }

  /// Drops the in-memory wrap without deleting the cloud document.
  /// Used while rewriting the online copy back to the account key.
  void forgetWrap() {
    record = null;
    dek = null;
    recoveryKey = null;
    metaLoaded = true;
  }

  Future<void> delete(String uid) async {
    await _documents.delete(UserCloudPaths.vault(uid));
    lock();
    record = null;
    metaLoaded = true;
  }
}
