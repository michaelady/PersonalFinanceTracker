# Play Data safety cheat-sheet — Zentho

Use this while filling **Play Console → App content → Data safety**. It matches the app on this branch (optional Firebase Auth, Firestore ciphertext, App Check, Android bill OCR). The question-by-question form, financial-features declaration, and IARC answers are in [`play-listing/play-console.md`](play-listing/play-console.md). Store text is in [`play-listing/listing.md`](play-listing/listing.md). This is not legal advice. If a dependency or a backend changes, answer the form again.

Privacy policy URL:

`https://michaelady.github.io/zentho-site/privacy.html`

Account deletion URL (also linked from the policy and from **Delete account** in the app):

`https://michaelady.github.io/zentho-site/delete-account.html`

## Form-level answers

| Question | Answer |
| --- | --- |
| Does the app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by the app encrypted in transit? | **Yes** (HTTPS only; cleartext is disabled) |
| Do you provide a way for users to request that their data be deleted? | **Yes**. In-app **Delete account**, plus the deletion URL above |

Deletion removes the Firebase Auth user and the Firestore documents under `users/{uid}`. The on-device copy remains until the user chooses **Clear all data** or uninstalls.

## Data types

| Data type | Collected? | Shared? | Optional? | Purpose | Notes for the form |
| --- | --- | --- | --- | --- | --- |
| Email address | Yes | No (processed by Google Firebase Auth) | Yes — only if the user signs in | App functionality, Account management | Google account email, or the email they type. Password accounts must verify it. |
| Name | Yes | No (processed by Google) | Yes — Google display name only | App functionality | Not asked for email/password accounts. |
| User IDs | Yes | No (Firebase uid) | Yes — only if the user signs in | App functionality, Account management | Firebase Authentication uid. |
| Financial info | Yes | No | The ledger is the app. Cloud copy is optional (sign-in). | App functionality | Accounts, transactions, budgets, goals, holdings. On device in normal app storage unless the user turns on an extra password. In Firestore only as AES-GCM ciphertext. An extra password is off by default and is not uploaded. With it off, the online copy opens from the signed-in account. |
| Photos | Yes, only if the user scans a bill on Android | Sent to OCR.space to read text. Not stored by Zentho. | Yes | App functionality | Web scan stays in the browser (Tesseract.js). Skip scan and type instead. |
| App activity / diagnostics | No product analytics | — | — | — | No Firebase Analytics `measurementId`. |
| Device or other IDs | App Check may process an integrity or reCAPTCHA Enterprise token | Processed by Google App Check | Tied to using cloud features once enforcement is on | App functionality, Fraud prevention, security, and compliance | Not used for ads. Web uses Fraud Defense (reCAPTCHA Enterprise). Play Integrity is not registered, and console enforcement is off, so Android does not send an App Check token yet. |
| Advertising ID | Not used | — | — | — | Declare **no** advertising ID. |

“Shared” in Play’s form means shared with a third party for their own purposes. Firebase and OCR.space are processors for app functionality. Do not mark data as sold. Do not mark it as shared for advertising.

## Encryption answers Play asks next to financial info

- Encrypted **in transit**: yes.
- Users can choose whether the cloud copy exists: yes (guest mode).
- The cloud copy is ciphertext before upload. An extra password is off unless the user turns it on in Settings. When it is on, the key is one the user holds (password / recovery key) and Zentho cannot reset it. When it is off, the signed-in account can open the copy. Say that in the privacy policy rather than inventing a Play checkbox the form does not have. Play’s “encrypted in transit” question is the one that must be Yes.

## Security practices (the section under Data safety)

| Practice | Answer |
| --- | --- |
| Data is encrypted in transit | Yes |
| Users can request data deletion | Yes — in-app and https://michaelady.github.io/zentho-site/delete-account.html |
| Independent security review | No, unless you have commissioned one |
| Uptime / Play Families | Not a Families app. Target audience 18+. |

## Permissions to be ready to justify

| Permission | Why |
| --- | --- |
| `INTERNET` | FX, quotes, Firebase, OAuth, Android bill OCR |
| `CAMERA` | Optional bill photo. `android.hardware.camera` is not required. |
| `READ_EXTERNAL_STORAGE` (max SDK 32) | CSV or image pick on older Android |

Photo and video library permissions are stripped. Gallery uses the system picker.

## Do not claim

- That Zentho holds, sends, or invests money.
- That a forgotten passphrase can be reset. It cannot.
- That quote API tokens are uploaded. They are not.
- Account deletion of cloud data until this build is the one on Play. Older builds only had local **Clear all data**.
