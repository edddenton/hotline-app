# Owner's guide

Hotline is a private photo-magazine viewer. The magazines stay on your MEGA account. The app downloads an issue when you open it, shows it like a magazine, and remembers which photos you liked.

This guide is for using the app. It does not ask you to write code.

## What the app does

- Signs in to your MEGA account.
- Lists every year folder under `/Hotline/issues/`, newest year first.
- Shows each issue as a cover and a title such as `Paisley - Morning Photo Shoot`.
- Opens an issue in a magazine reader. You can enlarge a photo, open the original image, and like photos.
- Keeps recently opened issues on the device so you can read them again, including when you are offline.
- Checks GitHub for a newer app version.
- On a Callback issue, lets you set a photo as the splash picture shown when the app starts.

The app does not upload new magazines. Publishing is a separate job, described in [PUBLISHING_GUIDE.md](PUBLISHING_GUIDE.md).

## Install and update

Releases are on GitHub: [https://github.com/edddenton/hotline-app/releases](https://github.com/edddenton/hotline-app/releases).

### Android

1. On the phone, open the latest release and download `app-release.apk`.
2. Open the downloaded file. Android may ask you to allow installs from the browser or Files app. Allow it for that install.
3. If an older debug build is already installed and will not update, uninstall it once, then install the release APK. Later releases signed with the same key update in place.

The app checks for a newer release when it starts, at most once a day, and again from Settings with **Check for updates**. A download starts only after you tap it. If Android asks, allow Hotline to install apps, then tap Download again.

### Windows

Two downloads are published:

- `hotline-setup.exe` is the installer. This is the usual choice. It installs Hotline for your Windows user and can add a Start menu shortcut.
- `hotline-windows.zip` is the portable copy. Unzip the whole folder and run `hotline.exe`. Do not copy only the `.exe`; the other files in the folder are required.

Windows 11 already includes WebView2, which the reader needs. If the reader cannot start, install the Evergreen WebView2 Runtime from Microsoft.

On Windows, **Check for updates** opens the installer download in the browser when that file is on the release. If the installer is missing, it opens the zip.

## Sign in

The login screen asks for your MEGA email and password. If the account uses two-factor sign-in, the app then asks for the 6-digit code from your authenticator app.

The password is not stored. After a successful sign-in, the app keeps a MEGA session on the device so the next launch can resume without typing the password again.

**Sign out** in Settings clears that saved session and the local cache.

If the saved sign-in is rejected by MEGA, the app returns to the login screen and says: `Saved sign-in could not be restored. Sign in again.`

## Library and year sections

After sign-in, the library shows one section per year folder. The year is written in the magazine display lettering. Inside a year, newer issues come first.

Each tile shows the cover and the issue title. The title comes from the issue's `.meta.json` file, normally `<Model> - <Set Title>`. If that title is missing, the app uses the file name.

Tap a cover to download and open the issue. A progress line appears while it downloads. The next open uses the cached copy if the MEGA file has not changed.

![Library on a phone](screenshots/library-phone.png)

![Library on a desktop window](screenshots/library-desktop.png)

## Reading an issue

The reader is the magazine itself. Tap a photo to enlarge it. In the enlarged view you can move between photos, like a photo, open the original image, and close the view.

**Open original** shows the full-resolution picture in the app, with pinch, zoom, and pan. On Windows you can also save that original image.

Back returns to the library.

## Likes

A heart marks a liked photo. The like is saved on the device immediately. About two seconds later the app uploads the likes file to MEGA. It also uploads when the app goes to the background.

Likes live on MEGA at:

`/Hotline/likes/<year>/<issue file name>.likes.json`

If two devices like photos in the same issue, the app merges the files. For each photo, the newer like or unlike wins. Each tag keeps its own newer choice, so a Pose picked on the phone and a Feet picked on the PC can both stay. Older duplicate copies are moved to the MEGA Rubbish Bin.

Do not edit likes files by hand. Bots that curate issues may read them, but must not change them. The full rules are in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

## Tags

A plain like is still one tap on the heart. The heart only likes or unlikes. It does not open the tag tray.

In the enlarged photo view, a **#** button sits next to the heart. Press it to open the tray, and press it again to close the tray. The tray stays open while you swipe through photos, and the chips change to the photo on screen. The side arrows still change photos while the tray is open. Closing the enlarged view also closes the tray.

The tray offers Pose, Face, Expression, Body, Feet, Angle, Setting, and Outfit. On a phone the chips wrap onto more than one line. Tap a tag to pick it. A selected positive chip fills green `#68FFA9`. Body and Feet open a smaller row of details. Tap the tag again to clear it. Picking a positive tag on a photo you have not liked also likes that photo.

**Not quite** switches the tray to reasons a photo did not work. Negative chips use orange `#FF6D35`. Negative tags do not change the like. Unliking a photo removes its positive tags and keeps any negative tags. The `#` button shows a small count when the current photo has tags, including the first time that photo is enlarged.

While an issue is open, the app checks MEGA about every 45 seconds, and again when the app comes back to the front, so a like or tag from the other device appears without leaving the issue.

On a PC, `T` opens or closes the tray while a photo is enlarged.

Tag names and the longer explanations live in `/Hotline/app/tags.json` on MEGA. If that file is missing, the app uses its built-in list. You can upload an edited `tags.json` to change a label or an explainer without updating the app. Keep each `id` the same, or old tags will no longer match.

Settings has **Your taste**, a short read-only summary, and **Rebuild taste profile**. The app also rebuilds that profile after startup sync. The profile is written to `/Hotline/app/taste-profile.json` and `taste-profile.md`. Do not edit those files.

A Saturday Callback issue is the past week's liked photos. You can like at most 4 of them. Those 4 feed the year-end Last Call. If 4 are already liked, another heart tap does nothing and the issue says `Callback picks are capped at 4. Unlike one to swap.` Unlike one, then like a different photo. A positive tag that would like a fifth photo is not saved, and the same note appears. Negative tags still work. Unliking always works. If two devices together leave more than 4 likes, none are deleted. The issue says how many to unlike, for example `5 picks: unlike 1 to get back to 4`.

A Last Call is the annual best-of. Liking a photo there still saves. The taste profile does not count that photo again if it already appeared in an earlier issue.

A Callback or Last Call issue can end with a Blind Pick. That is a photo the curator chose because the taste profile expected you to like it. Rate it from 1 to 5 on the card at the end of the issue. You can change the rating later. The Blind Pick photo can still be liked and tagged like any other photo.

Settings shows **Your taste**, and under it **Blind Pick average** when at least one Blind Pick has a rating.

How likes, tags, and the taste profile work, including what each tag means, is in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

## Splash

The splash is the picture shown while the app starts and syncs.

Only a Callback issue can set the splash. In that issue's enlarged photo view, use **Set as splash**. The app stores a pointer in `/Hotline/app/settings.json` and keeps a local copy of the picture.

**Clear splash** in Settings removes the splash picture. The next start then uses the plain startup screen until you set a new splash.

While startup sync runs, a short status line sits above the phone's navigation bar, for example `Syncing with Mega…` or `Syncing likes…`. If the device is offline, it says `Offline, showing saved issues`.

![Splash with the cover logo](screenshots/splash-logo.png)

## Cache and settings

Open Settings from the gear on the library screen.

![Settings on a phone](screenshots/settings-phone.png)

The picture is a preview of the Settings screen. The real screen uses the same labels.

- **Cache usage** shows how much space cached issues use, and how many issues are cached.
- **Cache size cap** defaults to 1 GB. You can choose 256 MB, 512 MB, 1 GB, 2 GB, or 4 GB.
- An issue that has not been opened for 7 days is removed from the cache.
- If the cache is over the cap, the least recently opened issues are removed first. The issue you are opening is kept.
- **Clear cache** deletes cached issues. The library list can still be shown from the last saved listing.
- **Check for updates** asks GitHub whether a newer release exists.
- **Diagnostics** opens the privacy-safe MEGA log. You can also long-press the version label on the login screen.
- **Clear splash** removes the splash picture.
- **Sign out** clears the saved session and the local cache.

The version and build number are shown in Settings and on the login screen. The current release line is `v1.2.0 (build 35)` until the next release.

## Offline

If MEGA cannot be reached, the app can still:

- resume the saved sign-in, unless MEGA has actually rejected it
- show the last library listing
- open issues that are already cached
- show likes that were saved on the device

New issues, and issues that were never opened on this device, need a network connection. Likes made offline stay on the device and upload when MEGA is reachable again.

A network failure does not sign you out. Only a real MEGA rejection of the saved session does.

## Diagnostics

Use Diagnostics when something fails and you want a record that is safe to share.

1. Open Settings and tap **Diagnostics**, or long-press the version label.
2. Tap **Copy/Share log**, or **Copy diagnostics** on an error screen.

The log records the app version, MEGA command names, request field names, response shapes, lengths, and error codes. It does not include the email, password, encryption keys, or session id.

If a message still looks wrong after you have read [TROUBLESHOOTING.md](TROUBLESHOOTING.md), copy the Diagnostics log before signing out or clearing the cache.
