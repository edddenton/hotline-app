# Release guide

This is the step-by-step for shipping a new Hotline app version. It assumes the code change is already reviewed and merged to `main`.

Do not tag a release from an unmerged branch.

## 1. Choose the version

Hotline uses a version name and a build number.

- Version name: `1.1.1`
- Build number: `30`
- Git tag: `v1.1.1`

The next release must use a higher build number, and normally a higher version name. Android uses the build number to decide that an APK is newer. The Windows installer version comes from the tag: the workflow passes the tag without the leading `v` to `windows/hotline.iss` as `MyAppVersion`.

Update both files so they match:

- `pubspec.yaml`: `version: 1.1.1+30`
- `lib/app_version.dart`: `versionName` and `buildNumber`

Also update any test that expects the visible label, currently `v1.1.1 (build 30)`:

- `test/version_label_test.dart`
- `test/mega_diagnostics_test.dart`
- `test/theme_preview_test.dart`

Update the tag example in the root `README.md`.

Add release notes at `docs/release-notes/<tag>.md`, for example `docs/release-notes/v1.1.1.md`. The publish job reads that file. If it is missing, the release job fails.

## 2. Check the tree

From the repository root:

```bash
flutter pub get
flutter analyze
flutter test
```

Both must finish with no errors. `flutter analyze` should end with `No issues found`. `flutter test` should end with `All tests passed`. Tests do not sign in to MEGA.

Also confirm the version files match before tagging:

```bash
grep '^version:' pubspec.yaml
grep versionName lib/app_version.dart
grep buildNumber lib/app_version.dart
```

Optional local builds:

```bash
flutter build apk --release
flutter build windows --release
```

`flutter build windows --release` only works on Windows. On Linux, the GitHub Windows job is the release build.

A local APK built without `android/key.properties` is debug-signed. Do not publish that APK. The GitHub release build is the one that uses the release key from the Actions secrets. After that build, the certificate SHA-256 must stay `b52c90a1d6fc8ae3f7b91230f680b2db3a86b6e619e49195cb40068bb04045a6`, so the new APK can upgrade an existing v0.6.1 install in place.

## 3. Merge, then tag

1. Merge the release commit to `main`.
2. Update the local copy and check out that merged commit:

```bash
git checkout main
git pull origin main
```

3. Create and push the tag:

```bash
git tag v1.1.1
git push origin v1.1.1
```

Use the real new tag, not an older example tag.

Pushing a tag that starts with `v` starts `.github/workflows/release.yml`. A normal push to `main` does not build a release.

## 4. What the workflow does

The workflow has four jobs.

1. **test** on Ubuntu: `flutter analyze` and `flutter test`.
2. **android** on Ubuntu: checks that the four signing secrets exist, builds the release APK, verifies the certificate SHA-256, verifies that the Material icon font is inside the APK, then uploads the APK as a workflow artifact.
3. **windows** on `windows-latest`: builds the Windows app, zips `build/windows/x64/runner/Release/`, builds `hotline-setup.exe`, and uploads both.
4. **publish**: downloads those artifacts and attaches them to the GitHub Release for the tag, using `docs/release-notes/<tag>.md` as the release notes.

The signing secrets, by name only, are:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

If a secret is missing, the Android job fails and no release APK is published.

## 5. Verify the release

Open [https://github.com/edddenton/hotline-app/releases](https://github.com/edddenton/hotline-app/releases) and the new tag.

Confirm all three files are attached:

- `app-release.apk`
- `hotline-windows.zip`
- `hotline-setup.exe`

Download the APK and check the signing certificate:

```bash
apksigner verify --print-certs app-release.apk
```

The SHA-256 digest must be:

`b52c90a1d6fc8ae3f7b91230f680b2db3a86b6e619e49195cb40068bb04045a6`

The workflow already fails if it does not match. Check it again on the downloaded file before telling the owner the release is ready.

Also confirm the APK contains `assets/flutter_assets/fonts/MaterialIcons-Regular.otf`. Without that font, refresh, settings, back, and download icons do not draw.

## 6. Test checklist

On Android:

- Install or update from the new APK.
- Sign in, or confirm the saved session resumes.
- The library shows year sections and covers.
- Open an issue, like a photo, and confirm the heart stays after leaving and returning.
- Settings shows the new version and build.
- Check for updates reports that the app is up to date.

On Windows:

- Install `hotline-setup.exe`, or run the unzipped folder.
- Repeat the same checks.
- Confirm the reader opens. If it does not, install WebView2.

If a check fails, do not publish a second tag with the same version. Fix the problem, bump the build number, and cut a new release.
