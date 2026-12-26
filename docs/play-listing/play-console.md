# Play Console answers — Zentho

Fill these in Play Console for `com.zentho.zentho`. Store text is in [`listing.md`](listing.md). Data-type detail is in [`../play-data-safety.md`](../play-data-safety.md). This is an operations checklist, not legal advice. If a screen's wording differs, answer the question that is actually on the screen, using the facts below.

## Data safety

Privacy policy URL: `https://michaelady.github.io/zentho-site/privacy.html`

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes**. Cleartext is off. Network calls use HTTPS. |
| Do you provide a way for users to request that their data be deleted? | **Yes**. In the app: signed-in **Delete account**. Public page: `https://michaelady.github.io/zentho-site/delete-account.html`. |
| Do you sell user data? | **No** |
| Account deletion link (if asked again) | The URL above |

Deletion removes the Firebase Auth user and the Firestore documents under `users/{uid}`. The copy on the phone stays until the user taps **Clear all data** or uninstalls. Say that if a follow-up question asks what remains.

For each data type, "shared" below means shared with a third party for that party's own purposes. Firebase and OCR.space process data so the app can run. Do not mark data as sold, and do not mark advertising as a purpose.

| Data type | Collected | Shared | Optional | Purposes |
| --- | --- | --- | --- | --- |
| Email address | Yes | No | Yes, only if the user signs in | App functionality, Account management |
| Name | Yes | No | Yes. Google display name only. Email sign-up does not ask for a name. | App functionality |
| User IDs | Yes | No | Yes, only if the user signs in | App functionality, Account management |
| Other financial info | Yes | No | The ledger is the product. The cloud copy exists only if the user signs in. | App functionality |
| Photos | Yes | No | Yes. Only if the user takes a bill photo on Android. | App functionality |
| Approximate location, precise location | No | — | — | — |
| Contacts, SMS, calendar | No | — | — | — |
| App interactions, in-app search, installed apps | No | — | — | — |
| Crash logs, diagnostics, analytics | No | — | — | No Firebase Analytics `measurementId` |
| Device or other IDs | App Check can send a token | Processed by Google App Check | Only when App Check is active | App functionality; Fraud prevention, security, and compliance |
| Advertising ID | No | — | — | Declare that the app does **not** use the advertising ID |

Notes you can paste if a box asks for detail:

- Financial info on the device is the ledger (accounts, transactions, budgets, goals, holdings). Firestore stores that ledger only as AES-GCM ciphertext under `users/{uid}`. The passphrase and the recovery key are not stored in Firestore. Quote API tokens are not uploaded.
- Android bill scan can send a photo to OCR.space to read text. Zentho does not keep the photo. Web scan uses Tesseract.js in the browser and does not send the image. The user can type the amount instead.
- Web App Check uses reCAPTCHA Enterprise (Fraud Defense). Android Play Integrity is **not** registered, and Play's App Check enforcement is off, so the Android app does not send an App Check token today. If you later register Play Integrity, update this answer.

Security practices on the same form:

| Practice | Answer |
| --- | --- |
| Data is encrypted in transit | Yes |
| Users can request data deletion | Yes |
| Independent security review | No, unless you have commissioned one |
| Uptime guarantee / Families | Not a Families app |

## Financial features

Play's declaration is easy to over-claim. Zentho is a tracker.

Answer **no** to every product that moves or lends money, including:

- personal loans, payday loans, lines of credit, earned wage access
- banking
- payments, transfers, or mobile wallets
- buy now, pay later
- cryptocurrency wallet, exchange, or mining
- insurance
- credit monitoring or credit reporting
- stock, fund, or crypto trading

If the form has a box for personal finance management, budgeting, or expense tracking, select **only** that. If it asks you to describe the feature, use:

> Personal finance tracker. Records spending, budgets, goals, and holdings on the device. Optional encrypted cloud copy. Does not hold, send, or receive money. Does not connect to banks. Not a loan, banking, payment, trading, or wallet app.

## Content rating (IARC)

| Topic | Answer |
| --- | --- |
| Violence | None |
| Sexual content or nudity | None |
| Profanity or crude humor | None |
| Controlled substances | None |
| Gambling, real or simulated | No |
| Users can purchase digital goods in the app | No |
| The app is a web browser or otherwise offers unrestricted web access | No |
| Shares the user's physical location with other users | No |
| Users can interact or share content with other users | Yes, in a limited way: a person can invite someone to a household ledger with a link. There is no public feed, no open profiles, and no public chat. |

Target the store listing at **18 and older** even if the questionnaire's computed rating is lower. Do not join Designed for Families.

## Target audience and ads

| Question | Answer |
| --- | --- |
| Target age | **18 and older** |
| Appeal to children | No |
| Designed for Families | No |
| Ads | **No**. The app does not show ads and does not use an ad SDK. |
| Advertising ID | No |

## News, health, government

| Declaration | Answer |
| --- | --- |
| News app | **No** |
| Health app | **No**. "Health" is only the name of a spending category. The app does not offer medical advice, fitness tracking, or health records. |
| Government app | **No** |

## App access

| Question | Answer |
| --- | --- |
| Is any part of the app restricted (login, location, membership)? | **No. Login is not required.** Guest use is the normal path. |
| Instructions for reviewers | Open the app. On setup, leave Google and email blank. Tap **Enter Zentho**. Home, Activity, Reports, Budgets, Goals, Invest, and Settings all work on this device. Sign-in on the User page is optional and is not needed to review the tracker. |

Do not put a password in this repo. If a later form insists on credentials because the sign-in buttons exist, create a throwaway account and type it only into Play Console's app-access form. A forgotten sync passphrase cannot be reset, so do not use an account whose passphrase you do not still have.

## Account deletion

| Question | Answer |
| --- | --- |
| Does the app allow users to create an account? | Yes (optional Google or email/password) |
| Deletion URL | `https://michaelady.github.io/zentho-site/delete-account.html` |
| In-app path | Settings or User → **Delete account** (shown when signed in) |
| What is deleted | The Firebase Auth user and that user's Firestore documents |
| What is not deleted by that button | The on-device ledger, until **Clear all data** or uninstall |

## Permissions

From `android/app/src/main/AndroidManifest.xml`. Photo and video library permissions are removed with `tools:node="remove"`.

| Permission | Why it is there | Required? |
| --- | --- | --- |
| `android.permission.INTERNET` | Exchange rates, market quotes, Firebase Auth, Firestore, Google sign-in, and Android bill text recognition | The app runs offline without it. Rates then stay on the offline table. |
| `android.permission.CAMERA` | Optional bill photo. `android.hardware.camera` is `required=false`. | No. The user can type the amount. |
| `android.permission.READ_EXTERNAL_STORAGE` (`maxSdkVersion` 32) | Pick a CSV or an image on Android 12 and older | No. Android 13 and newer use the system picker and do not get this permission. |

If Play asks about `READ_MEDIA_IMAGES` or similar, the manifest strips those. Do not justify broad photo-library access. The app does not request it.

## Target API, AAB, and Play App Signing

`android/app/build.gradle.kts` sets `compileSdk` and `targetSdk` to at least **36**. `minSdk` is the Flutter stable default (API 24 on the toolchain this branch uses). `versionName` is **1.0.10**. `versionCode` is **18** in `pubspec.yaml` (`1.0.10+18`). Split APKs add an ABI prefix; the AAB uses the pubspec versionCode. Release builds run R8, and the AAB contains the deobfuscation file. Dart symbols and `mapping.txt` are also CI artifacts.

CI (`.github/workflows/build-android.yml`) already builds the bundle:

1. Open a green **Build Android APK** run on this branch. The job also runs `flutter build appbundle --release --obfuscate --split-debug-info`.
2. In the log for **Configure release signing**, confirm it used the upload key, not the debug key. A debug-signed AAB must not be uploaded.
3. Download the artifact `zentho-android-aab` (`app-release.aab`).

Local equivalent, only if `android/key.properties` points at the same upload keystore:

```bash
flutter build appbundle --release
```

Output: `build/app/outputs/bundle/release/app-release.aab`.

Play App Signing is required for new apps. Turn it on. You upload with the existing upload key. Play re-signs with a key it holds.

Upload certificate SHA-256 (public):

`4D:12:72:92:3B:14:7F:3B:CA:6D:26:8F:CD:BB:FF:FC:C1:96:7D:CC:F5:0E:82:5F:1B:03:F6:26:6F:17:43:A2`

After Play App Signing is on, copy **both SHA-1 and SHA-256** of Play's **App signing key certificate** into Firebase → Project settings → Android app `com.zentho.zentho` (`1:1086631824200:android:db83e83a1a4a330153c17d`). Play Console → Test and release → App integrity → App signing key certificate. Those fingerprints are not the upload fingerprint and are not stored in this repo. If the page shows a deployment certificate, add that SHA-1 and SHA-256 as well. Google sign-in on devices that install from Play checks the Play certificate, not the upload key. Keep the upload fingerprint there as well.

## Testing tracks

1. **Internal testing** — upload the AAB here first. Testers on the internal list can install without the closed-test waiting period.
2. **Closed testing** — use this before production.
3. **Production** — do not apply until the track Play requires for this developer account is done.

Google has required **new personal** Play Console accounts to run a closed test with at least **12 testers opted in for 14 consecutive days** before production access. **Organization** accounts are not under that rule. The policy can change, and Play shows the rule that applies to the account. Check Test and release on this account and follow the banner there. Do not assume the 12-tester rule applies, and do not assume it does not.

PR #34 stays unmerged until you choose to merge it. This checklist does not publish a release.
