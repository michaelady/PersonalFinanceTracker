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
   - Register the **web** app → reCAPTCHA v3 → copy the **site key** into `DefaultFirebaseOptions.recaptchaV3SiteKey`.
   - Register an **Android** app with package `com.zentho.zentho` if you will ship on Play.
   - Add the SHA-256 of the **upload** key and of the **Play app-signing** key (Play Console → Test and release → App integrity).
   - Copy the Android `mobilesdk_app_id` into `androidAppId` and the Android client API key into `androidApiKey`. Until both are set, Android keeps using the web client through Identity Toolkit and **Play Integrity is not activated**.
   - For debug builds, App Check uses the debug provider. Run the app once, copy the debug token from logcat or the browser console, and add it under App Check → Manage debug tokens.
   - Leave **enforcement off** until a release build gets a token successfully. Then enforce App Check for Firestore and Authentication.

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
