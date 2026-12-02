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
   - Add the SHA-256 of the **upload** key and of the **Play app-signing** key (Play Console → Test and release → App integrity) before relying on native Google sign-in or Play Integrity.
   - **Leave enforcement off** for Firestore and Authentication. Turn it on only after a release build gets a web Enterprise token (and, later, a Play Integrity token) without errors.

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

No Cloud Functions. No service account. Hosting for the privacy policy is GitHub Pages (`web/privacy.html` and `web/delete-account.html`), not Firebase Hosting.
