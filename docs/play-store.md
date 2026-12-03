# Google Play Store — Zentho

Checklist for publishing the Android app. This is an operations guide, not legal advice.

**Do not commit keystores, `android/key.properties`, or Play / Firebase secrets.**

Live app: https://michaelady.github.io/PersonalFinanceTracker/
Privacy, deletion, and disclaimer: https://michaelady.github.io/zentho-site/

## Identity (do not change after the first upload)

| Field | Value |
| --- | --- |
| App name (listing + launcher) | Zentho |
| Dart package (`pubspec.yaml` `name`) | `zentho` |
| Android `applicationId` / `namespace` | `com.zentho.zentho` |
| Version | `pubspec.yaml` `version: 1.0.5+13`. People see **1.0.5** only (About, and APK asset `zentho-1.0.5.apk`). Play `versionCode` **13** stays internal and is not shown. |

Play treats `applicationId` as the app’s identity. Changing it later creates a different app.

Each new upload must increase `versionCode` (the number after `+`). Bump `versionName` when you want users to see a new marketing version.

```bash
# one-off override without editing pubspec
flutter build appbundle --release --build-name=1.0.1 --build-number=9
```

SDK targets (pinned in `android/app/build.gradle.kts`):

- `compileSdk` / `targetSdk`: at least **36** (Play requirement for new apps and updates as of 31 Aug 2026)
- `minSdk`: Flutter default (currently API 24 on current stable)

Launcher / adaptive icons: `android/app/src/main/res/mipmap-*` plus `mipmap-anydpi-v26`. Brand source: `assets/branding/zentho_app_icon.png`.

## 1. Upload key (never in git)

The permanent upload key already exists. It is a **PKCS12** keystore, alias `zentho-upload`, RSA 2048.

Certificate SHA-256 (public; this is not a secret):

`4D:12:72:92:3B:14:7F:3B:CA:6D:26:8F:CD:BB:FF:FC:C1:96:7D:CC:F5:0E:82:5F:1B:03:F6:26:6F:17:43:A2`

Add that fingerprint in both places:

- Firebase console → Project settings → Your apps → Android `com.zentho.zentho` → SHA certificate fingerprints.
- Play Console → Test and release → App integrity → App signing → upload key certificate.

Also add the **Play app-signing** certificate SHA-256 in Firebase after Play App Signing is turned on. That key is different and stays with Play.

GitHub Actions release builds read the keystore from repository secrets `ZENTHO_KEYSTORE_BASE64`, `ZENTHO_KEYSTORE_PASSWORD`, `ZENTHO_KEY_PASSWORD`, and `ZENTHO_KEY_ALIAS`. The workflow decodes the `.p12` under the runner temp directory (`scripts/ci-configure-android-signing.sh`). It is not committed and not uploaded as an artifact. If any secret is missing, Gradle signs with the debug key so the job still succeeds. Do not upload a debug-signed AAB to Play.

For a local release build, copy `android/key.properties.example` to `android/key.properties` and point `storeFile` at your local copy of the `.p12`. Both that file and the keystore are gitignored. Keep the passwords in a password manager. If you lose the upload key, Play App Signing can still ship updates after Play’s upload-key reset.

## 2. Build the AAB

```bash
./scripts/build-android-aab.sh
# or
flutter build appbundle --release
```

Output: `build/app/outputs/bundle/release/app-release.aab`

Without `android/key.properties` (local) or the `ZENTHO_KEYSTORE_*` secrets (CI), Gradle **debug-signs** the bundle so smoke builds work. **Do not upload a debug-signed AAB to Play.**

Play App Signing: in Play Console enable it (required for new apps). Play holds the app-signing key; you sign uploads with the upload keystore above.

## 3. Play Console — create the app

1. [Play Console](https://play.google.com/console) → **Create app**.
2. App name: **Zentho**. Default language: choose yours. Type: **App**. Free vs paid: typically **Free**.
3. Accept declarations (US export, content guidelines, etc.).
4. Dashboard → complete **App content** and **Store presence** until the first-release checklist is green.

### Store listing (draft copy — edit to taste)

- **Short description** (80 chars max): `Household budgets, multi-currency, and investment foresight.`
- **Full description**: Zentho is a personal finance tracker for households. It does not hold or move money and it is not financial advice. Keep shared and private ledgers, convert currencies, set budgets and goals, import CSV, and follow stock/ETF holdings. Works offline on this device. Optional Google or email sign-in syncs an encrypted copy; a forgotten passphrase cannot be recovered.
- **App category**: typically **Finance**.
- **Contact email**: required. Website: `https://michaelady.github.io/PersonalFinanceTracker/`
- **Privacy policy URL** (required): `https://michaelady.github.io/zentho-site/privacy.html`. Override the in-app link with `--dart-define=PRIVACY_POLICY_URL=...` if you move it.
- **Account deletion URL** (required for apps that offer accounts): `https://michaelady.github.io/zentho-site/delete-account.html`. The same action exists in the app under Account → Delete account.
- **Disclaimer URL**: `https://michaelady.github.io/zentho-site/disclaimer.html`. Data safety answers: [`docs/play-data-safety.md`](play-data-safety.md).

### Graphics

| Asset | Size | Notes |
| --- | --- | --- |
| High-res icon | **512 × 512** PNG, 32-bit, no alpha | Can start from `assets/branding/zentho_app_icon.png` |
| Feature graphic | **1024 × 500** PNG/JPG | Required. Teal/mint brand (`#0B6E6E`, `#E8F5F2`) |
| Phone screenshots | **2–8** images, JPEG/PNG, **16:9 or 9:16**, each side **320–3840 px** | Capture Home, accounts, budget, investments, settings |
| 7-inch / 10-inch tablet | optional; same aspect rules | Capture the desktop/rail layout on a wide window if you list tablets |
| Promo video | optional YouTube URL | |

Do not include Play badges or other stores’ marks on screenshots.

### Content rating

Complete the IARC questionnaire. Zentho is a finance utility with no user-generated public social feed, no ads in-app as of this checklist. Answer truthfully if that changes.

### Target audience

Likely **18+** (personal financial data). If you select under-18, COPPA / Families policies apply — do not do that unless the product is actually for children.

### News / Data safety / Advertising ID

- **News app**: no.
- **Advertising ID**: Zentho does not use ads; declare **no advertising ID** unless a dependency adds it (Play will flag the merged manifest).
- **Data safety**: fill from the table below. This is not a substitute for a privacy policy.

## 4. Data safety

Fill the form from [`docs/play-data-safety.md`](play-data-safety.md). Short version:

- Optional account (Google or email/password). Email verification is required before an email account syncs.
- Financial data stays on device if the user never signs in. If they sign in, Firestore stores AES-GCM ciphertext under `users/{uid}` only. The passphrase is not uploaded and cannot be reset.
- Encrypted in transit (HTTPS).
- Delete account in the app, and `https://michaelady.github.io/zentho-site/delete-account.html` if they cannot open the app.
- Android cloud backup of app data is **off**.
- Optional quote API tokens stay on the device.
- Bill scan on Android sends the photo to OCR.space. Web scan stays in the browser.

Permissions (merged manifest — justify in Play if asked):

| Permission | Why |
| --- | --- |
| `INTERNET` | FX, quotes, Firebase, OAuth |
| `CAMERA` | Bill / invoice photo scan (not required to install; `android.hardware.camera` is optional) |
| `READ_EXTERNAL_STORAGE` (max SDK 32) | CSV / image pick on older Android |

Photo/video library permissions are stripped so Play’s Photo and Video policy is not triggered; gallery uses the system picker.

## 5. Firebase / Google sign-in / App Check (Android)

Package `com.zentho.zentho` talks to the Firebase project in `lib/firebase_options.dart`. The Android app id and API key are filled in, so a device build can initialize the native Android Firebase app. **Play Integrity is not registered.** `playIntegrityRegistered` is false, so a release build does not activate it and a missing App Check token does not block the app. Web App Check uses reCAPTCHA Enterprise. Console enforcement stays off.

For Play:

1. Follow [`docs/firebase-deploy.md`](firebase-deploy.md): Google and email/password auth, Firestore rules, web App Check with reCAPTCHA Enterprise, Android app registration.
2. Add **SHA-1 and SHA-256** of the **upload** key and of the **Play app-signing** key (Play Console → Test and release → App integrity).
3. Register Play Integrity in App Check, confirm a release build can mint a token, then set `playIntegrityRegistered` to true. Leave enforcement off until that token succeeds.
4. Do not commit a service-account JSON. A `google-services.json` is unnecessary while the Dart config holds the public client fields.

## 6. Upload and test tracks

1. Play Console → **Test and release** → **Testing** → **Internal testing**.
2. Create a release → upload `app-release.aab` (upload-key signed).
3. Add testers (Gmail / Google Groups). Internal testing does not require a completed store listing for install, but production does.
4. Run through: first-run, local-only use, Google sign-in, CSV import/export, bill scan permission prompts, FX refresh, investments.
5. When ready: **Closed testing** (content rating must be complete) then **Production**.

Do not use the sideload APKs in `android-dist/` for Play. Those are debug-key APKs for phones.

## 7. CI

`.github/workflows/build-android.yml` builds release APKs **and** an AAB on pull requests and `main`. `.github/workflows/build-android-aab.yml` builds an AAB on version tags `v*` and on **workflow_dispatch**.

Both call `scripts/ci-configure-android-signing.sh`. Repository secrets:

| Secret | Purpose |
| --- | --- |
| `ZENTHO_KEYSTORE_BASE64` | Base64 of the PKCS12 upload keystore (`.p12`) |
| `ZENTHO_KEYSTORE_PASSWORD` | Store password |
| `ZENTHO_KEY_PASSWORD` | Key password |
| `ZENTHO_KEY_ALIAS` | `zentho-upload` |

The script writes the keystore and `key.properties` under `RUNNER_TEMP` and does not print the secrets. If any secret is missing (forks, or a pull request that cannot read secrets), the job still produces a **debug-signed** artifact for smoke tests — not for Play.

```bash
# encode the keystore for the secret (local machine only; do not commit the output)
base64 -w0 "$HOME/zentho-upload.p12"
```

## Adrian still needs to fill in

- [ ] Register upload-key SHA-256 `4D:12:72:92:3B:14:7F:3B:CA:6D:26:8F:CD:BB:FF:FC:C1:96:7D:CC:F5:0E:82:5F:1B:03:F6:26:6F:17:43:A2` in Firebase and Play app signing. Do not commit the keystore.
- [ ] Confirm Play package id stays `com.zentho.zentho` (shown version **1.0.5**; internal versionCode 13)
- [ ] Paste https://michaelady.github.io/zentho-site/privacy.html and https://michaelady.github.io/zentho-site/delete-account.html into Play
- [ ] Play developer account / contact email / physical address if Play asks
- [ ] 512×512 icon, 1024×500 feature graphic, phone screenshots
- [ ] Data safety + content rating + target audience in Console
- [ ] Firebase SHA-1 / SHA-256 for the Play signing keys, then register Play Integrity and only then set `playIntegrityRegistered`. Leave App Check enforcement off until tokens succeed
- [ ] `firebase deploy --only firestore:rules` after this ciphertext build is what users run
- [ ] First AAB on Internal testing, then production
