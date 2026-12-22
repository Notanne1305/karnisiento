# karnisiento

A Flutter app for pork inventory, POS, and debt management, backed by Firebase.

## Getting Started

### Environment setup (required)

Client configuration lives in a local `.env` file at the repository root. `.env` is gitignored and must exist as a Flutter asset before building or running the app.

1. Copy the template:
   - PowerShell: `Copy-Item .env.example .env`
   - Bash: `cp .env.example .env`
2. Fill in the values in `.env`.

`flutter build` / `flutter run` fail at the asset step if `.env` is missing. If `.env` exists but a required key is missing or empty, the app shows a "Configuration error" screen that names every missing key instead of crashing silently.

Never commit `.env`, `google-services.json`, or `GoogleService-Info.plist`; all are gitignored. Android builds also need a local `android/app/google-services.json` (copy `android/app/google-services.json.example` and fill in the values).

`lib/firebase_options.dart` reads its values from `.env`. Re-running `flutterfire configure` overwrites it with hardcoded keys; restore the env-driven version if you do.

### Tests

`flutter test` also requires the `.env` asset file to exist, so copy `.env.example` to `.env` first. `test/flutter_test_config.dart` seeds placeholder values with `dotenv.testLoad`, so the test suite does not need real keys.

## Security notes

Firebase API keys are client identifiers, not secrets. Keeping them in `.env` prevents them from being committed to GitHub, but they are still bundled into the built app. Real protection comes from:

- Firestore rules limited to `users/{uid}` (see `firestore.rules`).
- API key restrictions in Google Cloud (below).
- Firebase App Check (recommended next step; not enabled yet).

### Restrict the Firebase API keys (Google Cloud Console)

Do this for every API key in the Firebase project (Android, iOS, Web). Repeat whenever you add a new platform or signing key.

1. Confirm identifiers:
   - Android package name: `com.example.karnisiento` (`android/app/build.gradle.kts`).
   - iOS/macOS bundle ID: `com.example.karnisiento`.
2. Get your SHA-1 fingerprints:
   - Debug and release upload key: `cd android; .\gradlew.bat signingReport` (copy every SHA1), or `keytool -list -v -keystore <keystore> -alias <alias>`.
   - Play App Signing key (required if publishing through Google Play): Play Console → your app → Test and release → Setup → App integrity → App signing → copy the **App signing key certificate SHA-1** (and SHA-256).
3. Open the Google Cloud Console for the Firebase project → APIs & Services → Credentials.
4. Open the Android API key (its value is `FIREBASE_ANDROID_API_KEY` in `.env`).
5. Application restrictions → **Android apps** → Add an item for each combination:
   - Package name `com.example.karnisiento` + debug SHA-1.
   - Package name `com.example.karnisiento` + release/upload key SHA-1.
   - Package name `com.example.karnisiento` + Play App Signing SHA-1.
6. Optional: API restrictions → restrict the key to the Firebase APIs the app uses (Identity Toolkit, Token Service, Firebase Installations, Cloud Firestore, and Firebase Storage if used).
7. Save. Changes can take a few minutes. Requests from another package name or SHA-1 are rejected with 403.
8. Repeat for the Web key with HTTP referrer restrictions (your domains, plus `http://localhost:*` for development) and for the iOS/macOS key with iOS app restrictions (`com.example.karnisiento`).

If the app is published through Google Play, Google Play re-signs release builds with its app signing key. A missing Play App Signing SHA-1 in the API key restriction causes Google Sign-In and Firestore calls to fail with 403 in production even when debug builds work. Also add the Play App Signing SHA-1 in Firebase Console → Project settings → Your apps so the Google Sign-In OAuth client accepts release builds.

### Cloudinary uploads

The app stores only `CLOUDINARY_CLOUD_NAME` and an **unsigned** `CLOUDINARY_UPLOAD_PRESET`. The Cloudinary API secret must never be placed in the app, `.env`, or this repository.

Restrict the unsigned preset in the Cloudinary console (Settings → Upload → Upload presets → edit the preset whose name is in `CLOUDINARY_UPLOAD_PRESET`):

- Signing mode: **Unsigned**.
- Folder: fixed folder (for example `karnisiento`) so uploads cannot target arbitrary paths.
- Allowed formats: `jpg,jpeg,png,webp`.
- Max file size: e.g. 5 MB.
- Optional: moderation and unique filename.

### If keys were ever exposed

If any key or preset was ever committed, pushed, shared, or sent anywhere, regenerate it:

- Firebase API keys: Google Cloud Console → APIs & Services → Credentials → regenerate or replace the key, then update `.env` and re-download `google-services.json`.
- Cloudinary: reset the API secret in the Cloudinary console and delete/recreate the unsigned upload preset, then update `.env`.
