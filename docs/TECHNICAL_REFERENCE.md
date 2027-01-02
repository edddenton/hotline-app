# Technical reference

This is the developer note for Hotline. Owner-facing steps are in the other guides.

## Architecture

One Flutter codebase builds:

- Android, package `app.hotline.hotline`
- Windows desktop, using WebView2

The app talks to MEGA over HTTPS from Dart. There is no MEGA SDK and no Hotline server. Files are decrypted on the device.

Main areas:

| Path | Role |
| --- | --- |
| `lib/main.dart` | Startup, splash hold, session resume, update check |
| `lib/mega/` | MEGA login, tree, download, upload, Rubbish Bin moves |
| `lib/library/` | Issue matching, sort, cache, offline catalog |
| `lib/likes/` | Local likes, merge, debounced upload |
| `lib/splash/` | Splash pointer and `settings.json` |
| `lib/reader/` | Issue WebView, lightbox patch, original image |
| `lib/updates/` | GitHub Releases check |
| `kit/` | Magazine builder |

Issues are HTML files on MEGA. The reader injects a small lightbox layout patch and JavaScript bridges for likes, original images, and splash.

## MEGA client

`lib/mega/mega_client.dart` is a pure-Dart client.

### Login

1. `prelogin` (`us0`) returns the account version.
2. Version 2 derives the password key with PBKDF2 and the account salt. Version 1 uses the older iterated key.
3. Login (`us`) sends the user hash and a random 16-byte `sek`. Version 2 accounts reject a login that omits `sek` with EARGS (`-2`).
4. If MEGA returns `tsid`, that is the session id.
5. Otherwise MEGA returns `csid` and `privk`. The client decrypts the private RSA key with the master key, decrypts `csid`, and checks that bytes 16..27 match the user handle. The session id keeps leading zero bytes; treating it as a plain integer drops them and later calls fail.
6. The session id and master key are stored in platform secure storage.

A network failure during restore is not treated as a logout. Only a definitive MEGA auth rejection clears the saved session.

### Tree, cache, and `sn`

`fetch nodes` downloads the account tree. The parsed tree and the sequence number `sn` are cached on disk.

On the next launch the client calls the action-packet endpoint with that `sn` and applies adds, updates, and deletes. If the delta fails, it falls back to a full tree fetch. Transient network errors are retried.

### Download and upload

Downloads use the MEGA transfer URL, then AES-CTR decrypt and integrity check.

Uploads are limited to:

- `/Hotline/likes/...`
- `/Hotline/app/settings.json`
- `/Hotline/app/tags.json`
- `/Hotline/app/taste-profile.json`
- `/Hotline/app/taste-profile.md`

The client requests an upload URL, posts the encrypted bytes, then puts the new node. With API `v=3`, a successful put reply is often the sequence tag plus `[]` or `0`, not a node object. `putNodesSucceeded()` accepts a non-negative integer, a list, or a map. A negative integer is failure.

After a confirmed put, older nodes with the same name in that folder are moved to the Rubbish Bin. The client refuses to move nodes outside the likes and app folders.

### Dedupe and heal

On startup the app reads every likes copy and every `settings.json` copy, merges them, and writes one current file when needed. If the newest server copy already matches the merge, it skips the upload and only removes extras. If any copy cannot be read, it keeps the local file and does not delete the unread copies.

Likes saves are local first. Upload is debounced by about two seconds and flushed when the app pauses.

### Secrets in logs

Diagnostics and thrown errors pass through `redactMegaSecrets()`. Session ids, `csid`, `sek`, and key material are stripped. The log keeps command names, field names, shapes, lengths, and error codes.

## File formats

### Issue sidecar `<base>.meta.json`

```json
{
  "date": "2027-01-01",
  "title": "Paisley - Morning Photo Shoot",
  "magazine": "Hotline",
  "studio": "Lavish",
  "model": "Paisley",
  "set": "Morning Photo Shoot",
  "callback": false,
  "lastCall": false,
  "blindPick": "Lavish/Paisley/Morning Photo Shoot/04",
  "photoCount": 4
}
```

The library label uses `title` unless it is missing, empty, or exactly `Hotline`. Sort date uses `date`, then a date in the file name, then the MEGA upload time.

### Likes `<base>.likes.json`

The full schema, merge rules, and behavior are in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md). Merge rule: union of `shown`; for each photo ID, the greater like `ts` wins, including an unlike. Each tag, negative tag, and detail merges by its own timestamp. An unlike clears positive tags that are not newer than the unlike, and keeps negative tags. If a positive tag is still on, the photo is treated as liked.

A 1.0 likes file has only `liked` and `ts`. Hotline 1.1 loads that file and treats missing tags as empty. A 1.1 file adds optional `tags`, `negatives`, `callback`, and `lastCall`. `lastCall` is omitted when false, and two copies merge it with OR. A 1.2 file can also contain `blindPick` with `photoId`, `rating` 1 to 5, and `ts`. The newer `ts` wins. The field is omitted when unset. A 1.0 app ignores those extra fields. If a 1.0 app later rewrites the same likes file, it can drop the tags, because 1.0 writes only `liked` and `ts`.

An issue is a Last Call when its HTML contains `var lastCall = true;`, or its sidecar has `"lastCall": true`, or the title or file name contains `Last Call`. Opening it sets `lastCall: true` on the likes file. Likes and tags still save and display as usual. Only a Callback issue can set the splash.

### Tag definitions `/Hotline/app/tags.json`

Optional. If the file is missing, unreadable, or has an empty tag list, the app uses the built-in defaults in `lib/likes/tag_catalog.dart`. A present file replaces that whole list. The owner may edit labels and explainers. Each tag has `id`, `label`, `polarity` (`positive` or `negative`), `kind` (`taste` or `quality`), `explainer`, and optional `details`. `callbackMultiplier` defaults to 2. `callbackPickCap` defaults to 4. Keep every `id` stable. The full catalog is in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

### Taste profile

The app rebuilds `/Hotline/app/taste-profile.json` and `/Hotline/app/taste-profile.md` after startup sync, without blocking the splash, and again from Settings. The startup rebuild includes the splash photo bonus. The Settings rebuild uses the likes copies already on the device and does not pass the splash photo. A Last Call likes file skips every photo ID that also appears in a non-Last-Call likes file. Those repeats add no shown count, weight, penalty, tag score, or combination. A Last Call photo that never appeared earlier counts at weight 1. A Callback repeat that is unliked adds nothing. A liked Callback repeat adds `(callbackMultiplier - 1) * decay` to the model and to each positive tag and detail, and does not add shown weight. If a Callback file has more likes than `callbackPickCap`, only the newest picks count. Blind Pick ratings do not change tag or model scores. They are summarized in `blindPicks`. These files are derived. Do not edit them. The formula is in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

### Settings `/Hotline/app/settings.json`

```json
{
  "title": "Hotline",
  "ts": 1798820000000,
  "splash": {
    "year": "2027",
    "issue": "Paisley - Morning Photo Shoot",
    "photoId": "Lavish/Paisley/Morning Photo Shoot/01"
  }
}
```

`splash` is omitted when no splash is set.

### Local app settings

Cache cap and last update-check time are stored on the device, not in the MEGA settings file. Default cap is 1 GB. Cache entries older than 7 days since last open are removed, then least-recently-opened issues are removed until the cache is under the cap.

## Build and release

Flutter version used by CI: 3.50.4. Android builds use Java 21.

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```

A tag matching `v*` starts `.github/workflows/release.yml`. The workflow:

1. Runs analyze and tests on Ubuntu.
2. Builds a signed APK on Ubuntu and checks the certificate SHA-256.
3. Checks that the APK contains the Material icon font.
4. Builds the Windows zip and `hotline-setup.exe` on `windows-latest`.
5. Attaches `app-release.apk`, `hotline-windows.zip`, and `hotline-setup.exe` to the GitHub Release.

Android release signing secrets, by name only:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

The workflow writes `android/key.properties` for the CI build and deletes it afterward. That file is gitignored. A local release build without it falls back to the debug key and must not be published.

The expected release certificate SHA-256 is:

`b52c90a1d6fc8ae3f7b91230f680b2db3a86b6e619e49195cb40068bb04045a6`

## Change and rebuild locally

1. Install Flutter 3.50.4, the Android SDK for APKs, and Visual Studio C++ tools plus WebView2 for Windows.
2. From the repository root, run `flutter pub get`, `flutter analyze`, and `flutter test`.
3. `flutter run` uses the debug key.
4. Build outputs:
   - Android: `build/app/outputs/flutter-apk/app-release.apk`
   - Windows: `build/windows/x64/runner/Release/`
5. Do not commit MEGA credentials, session tokens, or the signing keystore.

Version name and build number live in both `pubspec.yaml` and `lib/app_version.dart`. Tests check that those two stay in sync.

The in-app update check reads `https://api.github.com/repos/edddenton/hotline-app/releases/latest` and compares the tag with the installed version.
