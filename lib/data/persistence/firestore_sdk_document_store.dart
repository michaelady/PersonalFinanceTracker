import 'package:cloud_firestore/cloud_firestore.dart';

import 'user_document_store.dart';

/// Firestore SDK documents. Used on web (and on Android once an Android app
/// id is configured). Values are plain JSON; timestamps are stored as strings
/// by the encrypting store.
class FirestoreSdkDocumentStore implements UserDocumentStore {
  FirestoreSdkDocumentStore({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<Map<String, dynamic>?> load(String path) async {
    final snap = await _db.doc(path).get();
    if (!snap.exists) return null;
    final data = snap.data();
    if (data == null) return null;
    return _stringKeyMap(data);
  }

  @override
  Future<void> save(String path, Map<String, dynamic> fields) {
    return _db.doc(path).set(fields);
  }

  @override
  Future<void> delete(String path) async {
    try {
      await _db.doc(path).delete();
    } on FirebaseException catch (e) {
      if (e.code == 'not-found') return;
      rethrow;
    }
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
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    return value;
  }
}
