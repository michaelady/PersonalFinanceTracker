import 'dart:io';

import 'package:fake_firebase_security_rules/fake_firebase_security_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final rules = File('firestore.rules').readAsStringSync();
  final security = FakeFirebaseSecurityRules(rules);

  const root = 'databases/(default)/documents';

  Map<String, dynamic> auth(String? uid) => {
        'request': {
          'auth': uid == null ? null : {'uid': uid},
        },
      };

  Map<String, dynamic> writeAs(
    String uid,
    Map<String, dynamic> data, {
    Map<String, dynamic>? existing,
  }) =>
      {
        'request': {
          'auth': {'uid': uid},
          'resource': {'data': data},
        },
        if (existing != null) 'resource': {'data': existing},
      };

  test('a signed-in user can read and write only their own tree', () {
    expect(
      security.isAllowed('$root/users/ada/data/snapshot', Method.read, variables: auth('ada')),
      isTrue,
    );
    expect(
      security.isAllowed('$root/users/ada/vault/keys', Method.read, variables: auth('ada')),
      isTrue,
    );
    expect(
      security.isAllowed('$root/users/bob/data/snapshot', Method.read, variables: auth('ada')),
      isFalse,
    );
    expect(
      security.isAllowed('$root/users/ada/data/snapshot', Method.read, variables: auth(null)),
      isFalse,
    );
    expect(
      security.isAllowed('$root/users/ada/data/snapshot', Method.delete, variables: auth('ada')),
      isTrue,
    );
    expect(
      security.isAllowed('$root/users/bob/data/snapshot', Method.delete, variables: auth('ada')),
      isFalse,
    );
  });

  test('plaintext ledger fields are rejected and ciphertext is allowed', () {
    final path = '$root/users/ada/data/snapshot';
    expect(
      security.isAllowed(
        path,
        Method.update,
        variables: writeAs('ada', {
          'ciphertext': 'aabb',
          'iv': 'cc',
          'cryptoVersion': 1,
          'updatedAt': '2026-12-02T00:00:00Z',
          'snapshot': null,
          'accounts': null,
          'transactions': null,
          'holdings': null,
          'passphrase': null,
          'recoveryKey': null,
        }),
      ),
      isTrue,
    );
    expect(
      security.isAllowed(
        path,
        Method.update,
        variables: writeAs('ada', {
          'snapshot': {'accounts': []},
          'ciphertext': null,
          'wrappedDek': null,
        }),
      ),
      isFalse,
    );
    expect(
      security.isAllowed(
        path,
        Method.update,
        variables: writeAs('bob', {
          'ciphertext': 'aabb',
          'snapshot': null,
          'accounts': null,
          'transactions': null,
          'holdings': null,
          'passphrase': null,
          'recoveryKey': null,
        }),
      ),
      isFalse,
    );
  });

  test('other collections are denied, household ciphertext is the exception', () {
    expect(
      security.isAllowed('$root/admin/secrets', Method.read, variables: auth('ada')),
      isFalse,
    );
    expect(
      security.isAllowed('$root/households/abc', Method.read, variables: auth(null)),
      isTrue,
    );
    final sealed = {
      'v': 2,
      'ciphertext': 'sealed',
      'iv': 'iv',
      'salt': 'salt',
      'inviteKeyHash': 'hash',
      'snapshot': null,
      'inviteKey': null,
      'accounts': null,
      'transactions': null,
      'holdings': null,
      'passphrase': null,
    };
    expect(
      security.isAllowed(
        '$root/households/abc',
        Method.update,
        variables: writeAs('ada', sealed, existing: {'inviteKeyHash': 'hash'}),
      ),
      isTrue,
    );
    expect(
      security.isAllowed(
        '$root/households/abc',
        Method.update,
        variables: writeAs(
          'ada',
          {...sealed, 'snapshot': {'accounts': []}},
          existing: {'inviteKeyHash': 'hash'},
        ),
      ),
      isFalse,
    );
  });
}
