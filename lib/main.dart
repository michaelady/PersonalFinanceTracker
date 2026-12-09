import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/auth/app_google_id_token_source.dart';
import 'data/auth/auth_service.dart';
import 'data/auth/firebase_auth_service.dart';
import 'data/auth/identity_toolkit_client.dart';
import 'data/auth/rest_google_auth_service.dart';
import 'data/auth/zentho_app_check.dart';
import 'data/crypto/account_ledger_key.dart';
import 'data/crypto/ledger_vault.dart';
import 'data/persistence/encrypting_user_cloud_store.dart';
import 'data/persistence/firestore_household_cloud_store.dart';
import 'data/persistence/firestore_rest_client.dart';
import 'data/persistence/firestore_rest_document_store.dart';
import 'data/persistence/firestore_rest_household_cloud_store.dart';
import 'data/persistence/firestore_sdk_document_store.dart';
import 'data/persistence/user_cloud_store.dart';
import 'data/persistence/user_document_store.dart';
import 'data/repositories/finance_repository.dart';
import 'data/services/household_cloud_store.dart';
import 'firebase_options.dart';

final zenthoNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AuthService auth = const SignedOutAuthService();
  UserCloudStore userCloud = const NoOpUserCloudStore();
  HouseholdCloudStore? householdCloud;
  LedgerVault? ledgerVault;
  if (DefaultFirebaseOptions.isConfigured) {
    try {
      final useNativeSdk = kIsWeb ||
          (defaultTargetPlatform == TargetPlatform.android &&
              DefaultFirebaseOptions.isAndroidConfigured);
      if (useNativeSdk) {
        await Firebase.initializeApp(
          options: kIsWeb
              ? DefaultFirebaseOptions.web
              : DefaultFirebaseOptions.android,
        );
        await ZenthoAppCheck.activate();
        auth = FirebaseAuthService(
          androidGoogleIdToken: defaultTargetPlatform == TargetPlatform.android
              ? AppGoogleIdTokenSource(
                  navigatorKey: zenthoNavigatorKey,
                  toolkit: IdentityToolkitClient(
                    appCheckTokenProvider: ZenthoAppCheck.token,
                  ),
                )
              : null,
        );
        final UserDocumentStore documents = FirestoreSdkDocumentStore();
        ledgerVault = LedgerVault(documents: documents);
        userCloud = EncryptingUserCloudStore(
          documents: documents,
          vault: ledgerVault,
          accountKey: (uid) =>
              AccountLedgerKey.derive(ledgerVault!.crypto.cipher, uid),
        );
        householdCloud = FirestoreHouseholdCloudStore();
      } else {
        // Native Firebase Auth rejects the web appId with INVALID_APP_ID.
        // Identity Toolkit + Firestore REST talk to the same project and rules.
        // Play Integrity is not registered. App Check stays off on this path
        // so a missing token does not block Identity Toolkit or Firestore.
        final toolkit = IdentityToolkitClient(
          appCheckTokenProvider: ZenthoAppCheck.token,
        );
        final restAuth = RestGoogleAuthService(
          toolkit: toolkit,
          tokenSource: AppGoogleIdTokenSource(
            navigatorKey: zenthoNavigatorKey,
            toolkit: toolkit,
          ),
        );
        await restAuth.restore();
        final userDocs = FirestoreRestClient(
          tokenProvider: restAuth.idToken,
          appCheckTokenProvider: ZenthoAppCheck.token,
        );
        final UserDocumentStore documents = FirestoreRestDocumentStore(userDocs);
        ledgerVault = LedgerVault(documents: documents);
        auth = restAuth;
        userCloud = EncryptingUserCloudStore(
          documents: documents,
          vault: ledgerVault,
          accountKey: (uid) =>
              AccountLedgerKey.derive(ledgerVault!.crypto.cipher, uid),
        );
        householdCloud = FirestoreRestHouseholdCloudStore(
          client: FirestoreRestClient(
            appCheckTokenProvider: ZenthoAppCheck.token,
          ),
        );
      }
    } catch (e, st) {
      debugPrint('Firebase failed to initialize: $e\n$st');
      auth = const SignedOutAuthService();
      userCloud = const NoOpUserCloudStore();
      householdCloud = null;
      ledgerVault = null;
    }
  }

  final repo = FinanceRepository(
    auth: auth,
    userCloud: userCloud,
    householdCloud: householdCloud,
    ledgerVault: ledgerVault,
  );
  runApp(
    ChangeNotifierProvider.value(
      value: repo,
      child: ZenthoApp(navigatorKey: zenthoNavigatorKey),
    ),
  );
  await repo.init();
}
