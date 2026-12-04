# Firebase setup and deploy

Zentho stays **local-only** until `lib/firebase_options.dart` has a real web `apiKey`, `appId`, and `projectId`. Empty values and `YOUR_` / `FILL_IN` placeholders do not turn cloud sync on.

Do not commit a service-account JSON, an admin SDK key, `google-services.json` if you treat it as private, `android/key.properties`, or a keystore. The web `apiKey` and the Android client API key are public client identifiers. They are not admin credentials.

The project already has public client values for `zentho-db83e` in that file. Replace them if you create a different Firebase project. Spark (no Blaze) is enough. Do not enable billing for this app.

## 1. Firebase console

1. [Firebase console](https://console.firebase.google.com/) → use the existing project or create one.
2. **Build → Authentication → Sign-in method**
   - Enable **Google**.
   - Enable **Email/Password**. Leave email-link (passwordless) off. The app sends a verification email itself.
   - Under **Settings → Authorized domains**, include `michaelady.github.io` and `localhost`.
3. **Build → Firestore Database** → create the database in production mode (region already `eur3` on the current project; do not recreate it).
4. **Build → App Check**
   - **Zentho Web** is registered with **Fraud Defense (formerly reCAPTCHA Enterprise)**. The plain reCAPTCHA v3 provider is deprecated and its secret field is disabled, so the app must not use it. The Enterprise site key is `DefaultFirebaseOptions.recaptchaV3SiteKey`. The web client activates `ReCaptchaEnterpriseProvider` with that key.
   - The **Android** app `com.zentho.zentho` is registered. Its app id is `androidAppId` and its client API key is `androidApiKey`.
   - **Play Integrity is not registered** for that Android app. `playIntegrityRegistered` stays `false`, so release builds do not activate Play Integrity. If no App Check token is available, sign-in and Firestore continue. Do not flip the flag until Play Integrity is registered and a release build can mint a token.
   - Add SHA-1 and SHA-256 fingerprints on the Android app (`com.zentho.zentho`, app id `1:1086631824200:android:db83e83a1a4a330153c17d`) before relying on native Google sign-in or Play Integrity. Credential Manager matches the **SHA-1 of the certificate that signed the installed APK**. SHA-256 alone does not satisfy that check.
     - **Upload key** (the permanent PKCS12 key, alias `zentho-upload`, RSA 2048). Certificate SHA-256: `4D:12:72:92:3B:14:7F:3B:CA:6D:26:8F:CD:BB:FF:FC:C1:96:7D:CC:F5:0E:82:5F:1B:03:F6:26:6F:17:43:A2`. This is already what the Android OAuth client `1086631824200-ofcllmtsta2khgskt1fgne4mc0m46r2n.apps.googleusercontent.com` was created from. Keep it. The upload SHA-1 is on that client; this repo does not store a second copy of the SHA-1 string.
     - **Play App signing key certificate** (required for Play Store installs). Play re-signs the app, so this is not the upload fingerprint above and it is not in this repo. Copy both SHA-1 and SHA-256 from Play Console → **Test and release → App integrity → App signing key certificate**. If that page shows a separate **deployment certificate** (quantum-ready / hybrid signing), or a **Download certificates** zip with `deployment_cert.der`, add that certificate's SHA-1 and SHA-256 as well. Credential Manager checks the deployment certificate when Play uses one.
   - The upload keystore and its passwords live only in GitHub Actions secrets (`ZENTHO_KEYSTORE_BASE64`, `ZENTHO_KEYSTORE_PASSWORD`, `ZENTHO_KEY_PASSWORD`, `ZENTHO_KEY_ALIAS`). CI decodes the keystore under the runner temp directory. Do not commit the `.p12` or `android/key.properties`.
   - **Leave enforcement off** for Firestore and Authentication. Turn it on only after a release build gets a web Enterprise token (and, later, a Play Integrity token) without errors.
5. **Google sign-in on Android** uses the **Web** OAuth client as `serverClientId`. There is no `google-services.json` in the repo, and one is not required for this build: the plugin is given the web client id in code. Do not commit a keystore or a downloaded `google-services.json` unless you are replacing the public client config on purpose.
   - **Web client** (keep, type Web application): `1086631824200-a62ucca9e472i6okfd1d7dol59r96v9c.apps.googleusercontent.com`. This is `DefaultFirebaseOptions.googleServerClientId`. Authorized redirect URIs must include `https://zentho-db83e.firebaseapp.com/__/auth/handler`. Do not pass the Android client id as `serverClientId`.
   - **Android client for the upload key** (keep): `1086631824200-ofcllmtsta2khgskt1fgne4mc0m46r2n.apps.googleusercontent.com`. Package `com.zentho.zentho`. This does not match a Play-signed install.
   - A Play Store install fails native sign-in with `GoogleSignIn:canceled: [16] Account reauth failed` until Firebase has the **App signing key certificate** SHA-1 and SHA-256. Add them under Firebase → Project settings → Your apps → Android `com.zentho.zentho` → Add fingerprint. Firebase creates a new Android OAuth client in Google Cloud → APIs & Services → Credentials. Do not delete the two clients above. The app then falls back to the in-app browser (web client) so sign-in can finish before those fingerprints exist. Native Credential Manager on Play still needs them. Release builds run R8 (`isMinifyEnabled` is true). Keep rules are in `android/app/proguard-rules.pro`. AGP packs `mapping.txt` into the AAB as `BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map`.
   - If Google Cloud → OAuth consent screen is still in **Testing**, add the Google account under Audience → Test users. Accounts that are not on that list are also reported as canceled.

## 2. Publish the rules

From a machine where `firebase login` has access to the project:

```bash
firebase deploy --only firestore:rules --project zentho-db83e
```

`firebase.json` points at `firestore.rules`. The rules:

- `users/{userId}/**` — read and delete only when `request.auth.uid == userId`. Writes must be ciphertext (`ciphertext`) or a wrapped data key (`wrappedDek`). Fields named `snapshot`, `accounts`, `transactions`, `holdings`, `passphrase`, or `recoveryKey` are rejected.
- `households/{id}` — invite links still work without an account. The document must be ciphertext. The invite key is not stored. The key hash cannot change on update.
- Every other path is denied.

Deploy the rules **after** the app build that writes ciphertext is what users run. An older app still writes a plaintext `snapshot` map, and these rules reject that write.

## 3. What you do not deploy from this repo

No Cloud Functions. No service account. Privacy, account deletion, and the disclaimer are hosted on the zentho-site GitHub Pages repo, not Firebase Hosting:

- https://michaelady.github.io/zentho-site/privacy.html
- https://michaelady.github.io/zentho-site/delete-account.html
- https://michaelady.github.io/zentho-site/disclaimer.html

`web/privacy.html`, `web/delete-account.html`, and `web/disclaimer.html` in this repo only redirect there.
