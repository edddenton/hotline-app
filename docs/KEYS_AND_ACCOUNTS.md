# Keys and accounts

This is the checklist of things the owner must hold himself. If a bot or a computer disappears, these are what make it possible to keep using, supporting, and publishing Hotline.

No secret values belong in this repository, in a chat, or in a screenshot. This page names the secrets. It does not contain them.

## GitHub

- Account: `edddenton`
- Repository: `edddenton/hotline-app`
- Releases: [https://github.com/edddenton/hotline-app/releases](https://github.com/edddenton/hotline-app/releases)

The owner needs to be able to sign in to that GitHub account, push a tag, and read Actions results. The repository is public. Do not commit credentials.

## GitHub Actions secrets

The release workflow reads four repository secrets. The owner must know that these names exist and must be able to replace them in GitHub if they are lost. The values themselves stay in GitHub, and in the owner's own backup.

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Where to check: GitHub repository, Settings, Secrets and variables, Actions.

If any of the four is missing, the Android release job fails on purpose. It will not publish a debug-signed APK.

## Android signing key

Release APKs are signed with one private keystore.

- Alias: `hotline`
- Certificate SHA-256: `B5:2C:90:A1:D6:FC:8A:E3:F7:B9:12:30:F6:80:B2:DB:3A:86:B6:E6:19:E4:91:95:CB:40:06:8B:B0:40:45:A6`

The same digest, without colons, is what the release workflow checks:

`b52c90a1d6fc8ae3f7b91230f680b2db3a86b6e619e49195cb40068bb04045a6`

A backup of the keystore is on MEGA at `/Hotline/app/signing/`.

Keep an offline copy as well, on a drive or other storage the owner controls and that is not only in MEGA or only on a bot's computer. Losing this key means installed copies cannot be updated. Users would have to uninstall Hotline and install a build signed with a new key.

Never commit the keystore, its password, or the base64 text.

## MEGA account

The owner must hold the MEGA account that contains:

- `/Hotline/issues/<year>/` for published issues
- `/Hotline/likes/<year>/` for likes files written by the app
- `/Hotline/app/settings.json` for the splash pointer
- `/Hotline/app/signing/` for the signing-key backup

The app asks for the MEGA email and password at sign-in. Those values are not stored in the repository. The saved session on a phone or PC is not a backup of the account password.

If the MEGA password or two-factor device is lost, publishing and sync stop until the account is recovered through MEGA.

## What must not live only with a bot

- GitHub login for `edddenton`
- The four Actions secret values
- The Android keystore and its passwords
- An offline copy of that keystore
- The MEGA login
- This repository

A bot may use these while helping. The owner still needs his own copies.
