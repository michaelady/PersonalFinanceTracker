import 'firestore_rest_client.dart';
import 'user_document_store.dart';

/// Firestore REST documents for Android builds that talk to the web Firebase
/// app (native Auth rejects the web app id).
class FirestoreRestDocumentStore implements UserDocumentStore {
  FirestoreRestDocumentStore(this._client);

  final FirestoreRestClient _client;

  @override
  Future<Map<String, dynamic>?> load(String path) => _client.getDocument(path);

  @override
  Future<void> save(String path, Map<String, dynamic> fields) {
    return _client.setDocument(path, fields);
  }

  @override
  Future<void> delete(String path) => _client.deleteDocument(path);
}
