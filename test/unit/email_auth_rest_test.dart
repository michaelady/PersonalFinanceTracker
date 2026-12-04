import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/auth/identity_toolkit_client.dart';
import 'package:zentho/data/auth/rest_google_auth_service.dart';

class _UnusedGoogleToken implements GoogleIdTokenSource {
  @override
  Future<String> getIdToken() async => 'unused';

  @override
  Future<void> signOut() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('email sign-up sends a verification email and stays unverified', () async {
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    final client = MockClient((request) async {
      calls.add(request.url.path);
      if (request.url.path.contains('accounts:signUp')) {
        return http.Response(
          jsonEncode({
            'localId': 'uid-email',
            'email': 'ada@example.com',
            'idToken': 'id-token',
            'refreshToken': 'refresh-token',
            'expiresIn': '3600',
            'emailVerified': false,
          }),
          200,
        );
      }
      if (request.url.path.contains('accounts:sendOobCode')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['requestType'], 'VERIFY_EMAIL');
        expect(body['idToken'], 'id-token');
        return http.Response(jsonEncode({'email': 'ada@example.com'}), 200);
      }
      return http.Response('not found', 404);
    });

    final auth = RestGoogleAuthService(
      toolkit: IdentityToolkitClient(httpClient: client, apiKey: 'test-key'),
      tokenSource: _UnusedGoogleToken(),
    );
    final user = await auth.signUpWithEmail(
      email: 'ada@example.com',
      password: 'long-password',
    );
    expect(user.needsEmailVerification, isTrue);
    expect(user.email, 'ada@example.com');
    expect(calls.any((path) => path.contains('accounts:signUp')), isTrue);
    expect(calls.any((path) => path.contains('accounts:sendOobCode')), isTrue);
  });
}
