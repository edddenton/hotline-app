# Hotline

Proof of concept for a private photo-magazine viewer. One Flutter codebase builds an Android APK and a Windows desktop app. Issues stay on MEGA and are decrypted on the device.

Handover documentation, including the owner's guide, publishing, releases, keys, and troubleshooting, is in [docs/README.md](docs/README.md).

This repository is public. Do not commit MEGA emails, passwords, session tokens, or signing keys.

## What the PoC does

1. Sign in to MEGA with email and password entered in the app. If the account asks for 2FA, the login screen shows a code field.
2. Keep the session in platform secure storage so the next launch can resume without typing the password again.
3. List every year folder under `/Hotline/issues/` as a dark grid of covers, newest year first and newest issue first, matching `Name.html` to `Name.cover.jpg`.
4. Download a tapped issue with a progress indicator, cache it in app-private storage, and open it in a WebView with JavaScript enabled. Open original shows the full-resolution image in an in-app viewer with pinch, zoom, pan, and save.
5. Check GitHub Releases for a newer version on launch, at most once a day, and from Settings. A download starts only after a tap. Android hands the APK to the system installer. Windows opens the zip download in the browser.
6. Keep cached issues for 7 days after they were last opened, with a default 1 GB cap and least-recently-opened eviction. Settings show cache usage, the cap, Clear cache, the app version, Check for updates, and Sign out. Cached issues and the last library listing remain available offline.
7. Sign-in errors name the failing MEGA step, such as prelogin or login, and do not include the email or password.
8. Show the app version and build on the login screen and in Settings.
9. Sign out, which clears the saved session and the local cache.
10. Copy a privacy-safe MEGA diagnostics trace from an error screen, or by long-pressing the version label. The trace records command names, request keys, response shapes, lengths, and error codes. It does not include the email, password, keys, or session id.

## MEGA approach

The official MEGA SDK is C++ and has no Flutter plugin. Building it for Android and Windows needs vcpkg, a long native compile, and extra CI minutes. This PoC talks to MEGA's HTTPS API from Dart and decrypts files locally with the same AES scheme used by MEGA clients. The official SDK remains the better long-term connector if a later build can package it cleanly.

## Requirements

- Flutter 3.50.4 stable
- Android SDK for APK builds
- Windows 11 with Visual Studio C++ tools and the WebView2 Runtime for desktop builds
- A MEGA account that already contains `/Hotline/issues/` with one folder per year

## Build

```bash
flutter pub get
flutter test
flutter build apk --release
flutter build windows --release
```

Android output: `build/app/outputs/flutter-apk/app-release.apk`

Windows output: `build/windows/x64/runner/Release/` (copy the whole folder)

Local `flutter run` and debug builds use the debug key and do not need a release keystore. A local `flutter build apk --release` also falls back to the debug key when `android/key.properties` is absent.

## Android release signing

Tagged releases sign the APK with a private PKCS12 keystore. The workflow reads these GitHub Actions repository secrets and never prints their values:

- `ANDROID_KEYSTORE_BASE64`: base64 of the PKCS12 keystore
- `ANDROID_KEYSTORE_PASSWORD`: keystore password
- `ANDROID_KEY_ALIAS`: key alias
- `ANDROID_KEY_PASSWORD`: key password

The Android job decodes the keystore to a temporary file outside the repository, writes `android/key.properties` for that build, and deletes both files afterward. `android/key.properties` is gitignored. If any secret is missing, the release job fails instead of publishing a debug-signed APK. After the build, CI checks that the APK certificate SHA-256 matches the release certificate and fails if it does not.

The first APK signed with this release key cannot upgrade an older debug-signed install. Uninstall the previous build once. Later releases signed with the same key can upgrade in place.

## Test

```bash
flutter analyze
flutter test
```

Unit tests cover cover/issue matching, year and issue sorting, cache lookup, eviction, version comparison, offline session restore, likes merging, upload path limits, and MEGA crypto helpers against known vectors. They do not sign in to MEGA.

Issue publishing is documented in `docs/PUBLISHING_GUIDE.md`. Build with:

```bash
python3 kit/make_issue.py --photos /path/to/photos --out /path/to/out --config issue.yaml --single-file
```

## Release builds

GitHub Actions builds only when a tag matching `v*` is pushed:

```bash
git tag v0.6.1
git push origin v0.6.1
```

The workflow runs analyze/tests, builds the Android APK on Ubuntu and a Windows zip on `windows-latest`, then attaches both files to the GitHub Release for that tag. The Android job requires the release signing secrets listed above.

## Device notes

- Android: sideload the APK. The app needs network access to reach MEGA.
- Windows: WebView2 ships with Windows 11. If the reader cannot start, install the Evergreen WebView2 Runtime.
- Pinch and double-tap zoom come from the issue HTML. The WebView also leaves JavaScript and zoom enabled.
