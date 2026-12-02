/// Raw Firestore document IO. Callers decide what the fields mean.
abstract class UserDocumentStore {
  Future<Map<String, dynamic>?> load(String path);

  Future<void> save(String path, Map<String, dynamic> fields);

  Future<void> delete(String path);
}

abstract final class UserCloudPaths {
  static String snapshot(String uid) => 'users/$uid/data/snapshot';

  static String vault(String uid) => 'users/$uid/vault/keys';
}
