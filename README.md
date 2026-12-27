# Zentho

Personal finance tracker with household budgets, multi-currency conversion, shared + private sections, and an investments foresight area. One Flutter codebase for **Android**, **Windows**, and **Web**.

## Highlights

- Offline-first local storage (SharedPreferences). Optional **Google or email** sign-in stores an **encrypted** copy of the ledger in Cloud Firestore. Guest use never uploads. The same sign-in is on first-run, User, and Settings.
- Same-device household profiles with **Shared** / **Private** visibility
- Main currency + per-account / per-transaction currency (**USD, EUR, GBP, JPY, CAD, AUD, CHF, RON**)
- Online FX refresh at app/site start (Frankfurter → open.er-api fallback), offline defaults otherwise
- Hybrid budgeting, **Available to spend**, end-of-period predictions, and multi-horizon forecast chart

- Manual transactions + CSV import
- Goals, recurring/subscription tracking, reports
- Stock/ETF holdings with Yahoo Finance quotes (Finnhub optional on web), allocation, and P/L
- Responsive UI (phone bottom nav / desktop rail) with widget + unit tests

## Live web app

https://michaelady.github.io/PersonalFinanceTracker/

Deployed automatically via GitHub Actions (`.github/workflows/deploy-web.yml`) on pushes to `main`.

## Accounts and encrypted sync

Unsigned-in use stays fully local. The app does not upload until `lib/firebase_options.dart` has a real web `apiKey`, `appId`, and `projectId` (placeholders such as `YOUR_` or `FILL_IN` keep local-only mode).

Signing in (first-run, Settings, or User):

- **Google**, or **email and password**. Email accounts must open the verification message before anything is uploaded.
- An **extra password is off by default**. A new install does not ask for one. The ledger stays in normal app storage. Settings → Extra password turns it on (you set the password) and off again (you confirm that password, and the ledger is written back as normal app storage). If a password wrap or a sealed local ledger already exists, the feature stays on and that data is not replaced.
- When the extra password is on, Zentho derives a key with PBKDF2-HMAC-SHA256 (600,000 iterations, random salt) and encrypts the ledger with AES-GCM. Firestore stores ciphertext at `users/{uid}/data/snapshot` and wrapped keys at `users/{uid}/vault/keys`. The password is not saved and **cannot be recovered** if you forget it. When it is off, the online copy is still ciphertext, opened with the signed-in account and no second password.
- Turning the extra password on shows a **recovery key** you can copy. Keep it outside Zentho. It is the other way to decrypt that copy.
- Quote API tokens and the quote cache stay on the device only.
- **Delete account** removes the Firestore documents and the Firebase Auth user. The on-device copy remains until you clear all data. The public deletion page is https://michaelady.github.io/zentho-site/delete-account.html.

Household invite links (`?hh=` + `k=`) are **not** identity and work without signing in. The shared document is ciphertext sealed with the invite key. The key is not stored in Firestore.

### Client config

Public client values for project `zentho-db83e` live in `lib/firebase_options.dart` (web config, Android app id and API key, and the web App Check site key). The web `apiKey` is not an admin secret. **Never commit a service-account JSON.** Analytics is off. Web App Check uses reCAPTCHA Enterprise (Fraud Defense), not reCAPTCHA v3. Play Integrity is not registered, so Android does not require an App Check token. Console enforcement stays off.

Console steps and `firebase deploy --only firestore:rules`: [`docs/firebase-deploy.md`](docs/firebase-deploy.md). Play Data safety: [`docs/play-data-safety.md`](docs/play-data-safety.md).

On unlock of an extra password that is already on: if the cloud ciphertext is newer (or this device has no ledger yet), it is decrypted into local storage. If only this device has data, it is encrypted and uploaded. Sign-out does not wipe the local copy and drops the key from memory. A plaintext `snapshot` left by an older build is read once. The next save stores ciphertext (account key, or the extra password if that is on).

## Run locally

```bash
flutter pub get

# Web
flutter run -d chrome

# Windows (on a Windows machine)
flutter run -d windows

# Android (device/emulator with Android SDK)
flutter run -d android
```

## Install on a phone (APK)

Most phones: download [`android-dist/Zentho-arm64.apk`](android-dist/Zentho-arm64.apk) (also produced by the **Build Android APK** GitHub Action). Open the file on the device and allow installs from that source if prompted.

```bash
./scripts/build-android-apk.sh
```

The release APK is signed with the Android debug key so you can sideload it. With `androidAppId` set, a device build can initialize the native Android Firebase app. Play Integrity stays off until it is registered (`playIntegrityRegistered`). Unsigned-in use stays on this device. See [`docs/firebase-deploy.md`](docs/firebase-deploy.md).

## Google Play (Android App Bundle)

Play uploads must be an **AAB** signed with an upload keystore, not the sideload APKs. Full checklist: [`docs/play-store.md`](docs/play-store.md). Privacy policy: https://michaelady.github.io/zentho-site/privacy.html. Account deletion: https://michaelady.github.io/zentho-site/delete-account.html. Disclaimer: https://michaelady.github.io/zentho-site/disclaimer.html. Data safety answers: [`docs/play-data-safety.md`](docs/play-data-safety.md).

```bash
cp android/key.properties.example android/key.properties
# point storeFile at the local PKCS12 upload key (alias zentho-upload); never commit it
./scripts/build-android-aab.sh
```

`applicationId` is `com.zentho.zentho`. The version people see is **1.0.10**. `pubspec.yaml` is `1.0.10+18` so Play gets versionCode 18, and that build number is not shown in the app or in APK file names. Do not change the application id after the first Play upload. Never commit `android/key.properties` or the keystore. CI release signing uses the `ZENTHO_KEYSTORE_*` secrets and falls back to the debug key when they are absent. The upload certificate SHA-256 must be registered in Firebase and Play app signing (`docs/firebase-deploy.md`).

## Test

```bash
flutter test
flutter analyze
```

## CSV import format

```csv
date,amount,type,category,account,note,currency,visibility
2026-08-01,42.50,expense,Groceries,Checking,Market,USD,shared
```

`type`: `income` | `expense`  
`visibility`: `shared` | `private` (optional)

## Brand

Zentho — teal / mint light modern finance UI. App icon lives in `assets/branding/zentho_app_icon.png`.
