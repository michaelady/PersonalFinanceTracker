import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../firebase_options.dart';
import 'auth_service.dart';

/// Firebase Auth REST (Identity Toolkit) so Android can sign in without a
/// native Firebase Android app id. Using the web `appId` with the Android
/// Firebase Auth SDK returns `INVALID_APP_ID`.
class IdentityToolkitClient {
  IdentityToolkitClient({
    http.Client? httpClient,
    String? apiKey,
    this.authHandlerUrl = DefaultFirebaseOptions.authHandlerUrl,
    this.appCheckTokenProvider,
  })  : _http = httpClient ?? http.Client(),
        _apiKey = apiKey ?? DefaultFirebaseOptions.web.apiKey;

  final http.Client _http;
  final String _apiKey;
  final String authHandlerUrl;
  final Future<String?> Function()? appCheckTokenProvider;

  Uri get _signInWithIdp => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=$_apiKey',
      );

  Uri get _createAuthUri => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:createAuthUri?key=$_apiKey',
      );

  Uri get _refresh => Uri.parse(
        'https://securetoken.googleapis.com/v1/token?key=$_apiKey',
      );

  Uri get _signUp => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$_apiKey',
      );

  Uri get _signInWithPassword => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$_apiKey',
      );

  Uri get _sendOobCode => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$_apiKey',
      );

  Uri get _lookup => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$_apiKey',
      );

  Uri get _delete => Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:delete?key=$_apiKey',
      );

  /// Google authorization URL for the project’s web OAuth client.
  Future<String> createGoogleAuthUri({String identifier = 'user@gmail.com'}) async {
    final json = await _postJson(_createAuthUri, {
      'identifier': identifier,
      'continueUri': authHandlerUrl,
      'providerId': 'google.com',
    });
    final uri = json['authUri'] as String?;
    if (uri == null || uri.isEmpty) {
      throw SignInException('Google sign-in did not return an auth URL');
    }
    return uri;
  }

  /// Direct Google implicit flow for the web OAuth client. Avoids a fake
  /// identifier hint from [createGoogleAuthUri].
  String buildGoogleAuthorizationUrl({String? nonce}) {
    return Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': DefaultFirebaseOptions.googleServerClientId,
      'redirect_uri': authHandlerUrl,
      'response_type': 'id_token',
      'scope': 'openid email profile',
      'nonce': nonce ?? randomAuthNonce(),
      'prompt': 'select_account',
    }).toString();
  }

  static String randomAuthNonce() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<IdentityToolkitSession> signInWithGoogleIdToken(String idToken) async {
    final json = await _postJson(_signInWithIdp, {
      'requestUri': authHandlerUrl,
      'postBody': 'id_token=$idToken&providerId=google.com',
      'returnSecureToken': true,
      'returnIdpCredential': true,
    });
    return IdentityToolkitSession.fromJson(json).copyWith(
      emailVerified: json['emailVerified'] as bool? ?? true,
      providerIds: const ['google.com'],
    );
  }

  Future<IdentityToolkitSession> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    final json = await _postJson(_signUp, {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    final session = IdentityToolkitSession.fromJson(json).copyWith(
      email: json['email'] as String? ?? email,
      emailVerified: json['emailVerified'] as bool? ?? false,
      providerIds: const ['password'],
    );
    await sendEmailVerification(session.idToken);
    return session;
  }

  Future<IdentityToolkitSession> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final json = await _postJson(_signInWithPassword, {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    });
    return IdentityToolkitSession.fromJson(json).copyWith(
      email: json['email'] as String? ?? email,
      emailVerified: json['emailVerified'] as bool? ?? false,
      providerIds: const ['password'],
    );
  }

  Future<void> sendEmailVerification(String idToken) async {
    await _postJson(_sendOobCode, {
      'requestType': 'VERIFY_EMAIL',
      'idToken': idToken,
    });
  }

  Future<IdentityToolkitSession> lookup(IdentityToolkitSession session) async {
    final json = await _postJson(_lookup, {'idToken': session.idToken});
    final users = json['users'];
    if (users is! List || users.isEmpty || users.first is! Map) {
      throw const SignInException('Could not refresh the account');
    }
    final user = Map<String, dynamic>.from(users.first as Map);
    final providers = <String>[];
    final info = user['providerUserInfo'];
    if (info is List) {
      for (final item in info) {
        if (item is Map && item['providerId'] is String) {
          providers.add(item['providerId'] as String);
        }
      }
    }
    return session.copyWith(
      email: user['email'] as String? ?? session.email,
      displayName: user['displayName'] as String? ?? session.displayName,
      emailVerified: user['emailVerified'] as bool? ?? session.emailVerified,
      providerIds: providers.isEmpty ? session.providerIds : providers,
    );
  }

  Future<void> deleteAccount(String idToken) async {
    await _postJson(_delete, {'idToken': idToken});
  }

  Future<IdentityToolkitSession> refresh(String refreshToken) async {
    final headers = await _headers();
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    final response = await _http.post(
      _refresh,
      headers: headers,
      body: {
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
      },
    );
    final json = _decode(response);
    final idToken = json['id_token'] as String? ?? json['idToken'] as String?;
    final newRefresh =
        json['refresh_token'] as String? ?? json['refreshToken'] as String?;
    final uid = json['user_id'] as String? ?? json['userId'] as String?;
    final expiresIn = json['expires_in'] as String? ?? json['expiresIn'] as String?;
    if (idToken == null || idToken.isEmpty || uid == null || uid.isEmpty) {
      throw SignInException('Could not refresh the signed-in session');
    }
    return IdentityToolkitSession(
      uid: uid,
      idToken: idToken,
      refreshToken: newRefresh ?? refreshToken,
      expiresAt: _expiry(expiresIn),
    );
  }

  Future<Map<String, String>> _headers() async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    try {
      final appCheck = await appCheckTokenProvider?.call();
      if (appCheck != null && appCheck.isNotEmpty) {
        headers['X-Firebase-AppCheck'] = appCheck;
      }
    } catch (_) {
      // Enforcement is off. Sign-in continues without an App Check token.
    }
    return headers;
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri,
    Map<String, dynamic> body,
  ) async {
    final response = await _http.post(
      uri,
      headers: await _headers(),
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw SignInException('Unexpected auth response');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SignInException(_errorMessage(decoded));
    }
    return decoded;
  }

  static String _errorMessage(Map<String, dynamic> json) {
    final error = json['error'];
    final raw = error is Map && error['message'] is String
        ? error['message'] as String
        : 'Sign-in failed';
    if (raw.startsWith('WEAK_PASSWORD')) {
      return 'Use a longer password (at least 8 characters).';
    }
    switch (raw) {
      case 'EMAIL_EXISTS':
        return 'An account already exists for that email.';
      case 'INVALID_EMAIL':
        return 'Enter a valid email address.';
      case 'INVALID_LOGIN_CREDENTIALS':
      case 'EMAIL_NOT_FOUND':
      case 'INVALID_PASSWORD':
        return 'Email or password is incorrect.';
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'Too many attempts. Wait and try again.';
      case 'CREDENTIAL_TOO_OLD_LOGIN_AGAIN':
        return 'Sign in again, then delete the account.';
      default:
        return raw;
    }
  }

  static DateTime _expiry(String? expiresIn) {
    final seconds = int.tryParse(expiresIn ?? '') ?? 3600;
    return DateTime.now().toUtc().add(Duration(seconds: seconds - 60));
  }
}

class IdentityToolkitSession {
  const IdentityToolkitSession({
    required this.uid,
    required this.idToken,
    required this.refreshToken,
    required this.expiresAt,
    this.email,
    this.displayName,
    this.emailVerified = true,
    this.providerIds = const ['google.com'],
  });

  final String uid;
  final String idToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String? email;
  final String? displayName;
  final bool emailVerified;
  final List<String> providerIds;

  AuthUser get user => AuthUser(
        uid: uid,
        email: email,
        displayName: displayName,
        emailVerified: emailVerified,
        providerIds: providerIds,
      );

  bool get isExpired => !DateTime.now().toUtc().isBefore(expiresAt);

  IdentityToolkitSession copyWith({
    String? uid,
    String? idToken,
    String? refreshToken,
    DateTime? expiresAt,
    String? email,
    String? displayName,
    bool? emailVerified,
    List<String>? providerIds,
  }) {
    return IdentityToolkitSession(
      uid: uid ?? this.uid,
      idToken: idToken ?? this.idToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      emailVerified: emailVerified ?? this.emailVerified,
      providerIds: providerIds ?? this.providerIds,
    );
  }

  factory IdentityToolkitSession.fromJson(Map<String, dynamic> json) {
    final uid = json['localId'] as String? ?? json['userId'] as String?;
    final idToken = json['idToken'] as String?;
    final refresh = json['refreshToken'] as String?;
    if (uid == null || uid.isEmpty || idToken == null || refresh == null) {
      throw SignInException('Sign-in did not return a session');
    }
    return IdentityToolkitSession(
      uid: uid,
      idToken: idToken,
      refreshToken: refresh,
      expiresAt: IdentityToolkitClient._expiry(json['expiresIn'] as String?),
      email: json['email'] as String?,
      displayName: json['displayName'] as String?,
      emailVerified: json['emailVerified'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'idToken': idToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt.toIso8601String(),
        'email': email,
        'displayName': displayName,
        'emailVerified': emailVerified,
        'providerIds': providerIds,
      };

  factory IdentityToolkitSession.fromStored(Map<String, dynamic> json) {
    final providers = json['providerIds'];
    return IdentityToolkitSession(
      uid: json['uid'] as String,
      idToken: json['idToken'] as String,
      refreshToken: json['refreshToken'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String).toUtc(),
      email: json['email'] as String?,
      displayName: json['displayName'] as String?,
      emailVerified: json['emailVerified'] as bool? ?? true,
      providerIds: providers is List
          ? [for (final item in providers) item.toString()]
          : const ['google.com'],
    );
  }
}

/// Pulls a Google `id_token` out of a redirect URL (fragment or query).
String? googleIdTokenFromRedirect(String url) {
  final cleaned = url.trim().replaceAll('"', '');
  if (cleaned.isEmpty) return null;
  final params = _oauthParams(cleaned);
  final error = params['error'];
  if (error != null && error.isNotEmpty) {
    final description = params['error_description'] ?? error;
    throw SignInException(
      description.replaceAll('+', ' '),
    );
  }
  final token = params['id_token'];
  if (token != null && token.isNotEmpty) return token;
  return null;
}

Map<String, String> _oauthParams(String url) {
  final params = <String, String>{};
  final uri = Uri.tryParse(url);
  if (uri != null) {
    if (uri.fragment.isNotEmpty) {
      params.addAll(Uri.splitQueryString(uri.fragment));
    }
    params.addAll(uri.queryParameters);
  }
  final hash = url.indexOf('#');
  if (hash >= 0 && hash < url.length - 1) {
    params.addAll(Uri.splitQueryString(url.substring(hash + 1)));
  }
  return params;
}
