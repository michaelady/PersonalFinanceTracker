import 'dart:convert';
import 'dart:typed_data';

import 'vault_cipher.dart';

/// Key for the online copy when the extra password is off.
///
/// Firestore still stores ciphertext (the rules reject a plaintext ledger).
/// The key is derived from the account id, so any signed-in session can open
/// the copy without a second password. It is not a user-chosen secret.
abstract final class AccountLedgerKey {
  static const domain = 'zentho-account-ledger-v1:';

  static Future<Uint8List> derive(VaultCipher cipher, String uid) {
    return cipher.sha256(Uint8List.fromList(utf8.encode('$domain$uid')));
  }
}
