# Troubleshooting

This lists the messages the app can show, how to use Diagnostics, the bugs already fixed, and what to do if MEGA changes its API.

## How to use Diagnostics

1. Open Settings and tap **Diagnostics**, or long-press the version label on the login screen.
2. Copy the log.
3. Share that copy if someone is helping. It is written so it does not include the email, password, keys, or session id.

Copy the log before signing out or clearing the cache. Those actions remove local state that may explain the failure.

The log starts with the app version, for example `Hotline v1.1.3 (build 32)`, then `MEGA API diagnostics`. After **Tags** is pressed, a working 1.1.2 log contains `tray open`. A chip tap then contains `tray save` and `tags saved`. `tags.json missing, using built-in defaults` means MEGA has no tag file yet, which is normal. If it says `No API calls recorded yet.`, the app has not talked to MEGA since launch.

## User-facing messages

| Message | What it means | What to do |
| --- | --- | --- |
| `Enter your MEGA email and password.` | One of the login fields is empty. | Fill both fields. |
| `Enter the 6-digit code from your authenticator app.` | MEGA asked for two-factor sign-in. | Enter the current code. |
| `Email or password is incorrect.` | MEGA rejected the login. | Check the email and password. |
| `No network connection. Connect and try again.` | The device has no network. | Reconnect and sign in again. |
| `Could not sign in. Check the network and try again.` | Sign-in failed for a reason that was not a MEGA error message. | Check the network, then Diagnostics. |
| `Saved sign-in could not be restored. Sign in again.` | MEGA rejected the saved session. | Sign in again. Likes already uploaded stay on MEGA. |
| `MEGA session expired. Sign in again. Likes stay on this device.` | The session expired while the library was open. | Sign in again. Local likes are kept. |
| `Could not load the issue folder.` | The library could not be read and there is no saved listing. | Check the network and that `/Hotline/issues/` exists. |
| `No issues found in /Hotline/issues/.` | The folder is missing or has no `.html` issues. | Publish an issue, or check the MEGA path. |
| `Showing the saved library. You are offline.` | MEGA could not be reached, so the last listing is shown. | Read cached issues, or reconnect and refresh. |
| `Could not download this issue.` | The issue download failed. | Check the network and try again. |
| `This issue is no longer in the MEGA folder.` | The issue was removed or renamed after the library loaded. | Refresh the library. |
| `Could not open the issue viewer.` | The reader failed to start. | On Windows, check WebView2. Then try again. |
| `Could not open the original image.` | The full-resolution photo could not be opened. | Reopen the issue and try again. |
| `Could not save the original image.` | Saving the original failed. | Check free disk space and folder permission. |
| `Hotline is up to date.` | The installed version is the latest GitHub release. | Nothing to do. |
| `Could not check for updates.` | GitHub could not be reached or returned an error. | Try again later. |
| `Hotline vX.Y.Z is available.` | A newer release exists. | Tap through and download only if you want the update. |
| `Allow Hotline to install apps, then tap Download again.` | Android has not allowed this app to install updates. | Allow installs for Hotline, then download again. |
| `Could not download the update.` | The update download or installer handoff failed. | Download the APK or installer from the GitHub release page. |
| `This release has no Android download.` | The latest release has no APK. | Use the GitHub release page, or publish a complete release. |
| `This release has no Windows download.` | The latest release has neither installer nor zip. | Use the GitHub release page, or publish a complete release. |
| `Could not open the download.` | Windows could not open the download link. | Open the release page in a browser. |
| `MEGA prelogin returned an unexpected response.` | MEGA's first login reply was not the expected shape. | Copy Diagnostics. See "If MEGA changes its API". |
| `MEGA prelogin did not return an account salt.` | A version 2 account reply had no salt. | Copy Diagnostics. |
| `This MEGA account version is not supported.` | The account version is not 1 or 2. | Copy Diagnostics. The client may need an update. |
| `MEGA login returned an unexpected response.` | The login reply was not the expected shape. | Copy Diagnostics. |
| `Could not decrypt the MEGA session.` | The session id could not be recovered from the login reply. | Sign in again. If it repeats, copy Diagnostics. |
| `MEGA did not return a session.` | Login succeeded in shape but gave no session id. | Copy Diagnostics. |
| `Could not load the MEGA file tree.` | The account file list could not be read. | Check the network and retry. |
| `MEGA action packets returned an empty response.` | The incremental tree update was empty. | Refresh. The app can fall back to a full tree fetch. |
| `Folder ... was not found in this MEGA account.` | A required MEGA folder is missing. | Check `/Hotline/issues/`, `/Hotline/likes/`, and `/Hotline/app/`. |
| `This MEGA node cannot be downloaded.` | The selected MEGA item is not a downloadable file. | Refresh the library. |
| `MEGA did not return a download URL.` | MEGA did not give a download address. | Retry. If it repeats, copy Diagnostics. |
| `MEGA transfer quota reached. Try again later.` | MEGA's transfer limit was hit. | Wait, then retry. |
| `MEGA download failed (...).` | The file transfer failed. The number is the HTTP status. | Retry. |
| `Downloaded size did not match the MEGA file.` | The download was incomplete. | Retry. |
| `MEGA file integrity check failed.` | The decrypted file did not match MEGA's checksum. | Retry. If it repeats, the MEGA file may be damaged. |
| `MEGA ... failed: proof-of-work challenge was rejected.` | MEGA asked for a proof-of-work check and rejected it. | Retry. |
| `MEGA is temporarily unavailable.` | MEGA returned a temporary server error. | Wait and retry. |
| `MEGA ... failed with an empty response (HTTP ...).` | MEGA returned no body. | Retry and copy Diagnostics. |
| `MEGA ... failed (-2).` | MEGA rejected the request arguments. | Copy Diagnostics. This was the v2 login bug when `sek` was missing. |
| `MEGA ... failed (-9).` | MEGA said the item or request was not found, outside login. | Refresh. The file may have moved. |
| `The MEGA session expired. Sign in again.` | MEGA error `-15`. | Sign in again. |
| `This MEGA account is blocked.` | MEGA error `-16`. | Check the MEGA account on the MEGA website. |
| `MEGA ... failed (...).` | Another MEGA error code. | Copy Diagnostics and look up the code. |
| `MEGA path ... is not a folder.` | A path the app expected to be a folder is a file. | Fix the MEGA folder layout. |
| `MEGA folder ... cannot be created.` | The app could not create a likes or app folder. | Check MEGA permissions and free space. |
| `Hotline will not move that MEGA node.` | The app refused to move a file outside its allowed folders. | Do not ask the app to rearrange other MEGA files. |
| `MEGA Rubbish Bin was not found.` | The account Rubbish Bin could not be found, so duplicates were not moved. | Copy Diagnostics. |
| `MEGA could not move every extra copy of ...` | Duplicate cleanup did not finish. | Refresh later. Do not upload another copy. |
| `MEGA still has ... copies of ... after cleanup.` | More than one file with that name remains. | Refresh. If it remains, move extras to the Rubbish Bin by hand. |
| `MEGA did not return an upload URL.` | A likes or settings upload could not start. | Check the network and retry the like. |
| `MEGA upload failed.` | The encrypted upload did not finish. | Retry. The local like is kept. |
| `MEGA did not store the uploaded file.` | MEGA did not confirm the new file. | Refresh and check MEGA. |
| `MEGA did not create the folder.` | A likes or app folder was not created. | Retry after refresh. |
| `MEGA folder ... was not found after it was created.` | The new folder did not appear in the tree. | Refresh. |
| `Hotline will not create ...` | The app refused to create a folder outside its allowed paths. | Use `/Hotline/likes/` and `/Hotline/app/` only. |
| `Hotline will not write ...` | The app refused to write a file outside its allowed paths. | Likes and settings are the only files the app writes. |
| `Sign in to MEGA first.` | An action needed a signed-in session. | Sign in. |
| `Diagnostics copied.` | The log was copied. | Paste it somewhere safe. |

## Bugs already hit, and the fixes

### Stale session trap

A saved session could fail to restore, and the app treated that as a reason to stay stuck or sign out badly. The fix returns to the login screen only when MEGA actually rejects the session. A network failure keeps the saved session.

### Chunked POST `-2`

MEGA version 2 login failed with error `-2` because the client omitted the `sek` session key. Official clients send a random 16-byte `sek`. The login request now includes it.

### Session id lost leading zeros

The encrypted session id was rebuilt as a number, which dropped leading zero bytes. Later MEGA calls then failed. The client now keeps the raw decrypted bytes and checks the user handle inside them.

### Offline sign-out

A temporary network failure during startup was treated like a rejected login, so the app signed out while offline. Restore now signs out only on a definitive MEGA auth rejection. Offline, the saved library and cache remain available.

### Duplicate nodes and the v3 put reply

MEGA API `v=3` often answers a successful upload with a sequence tag and an empty list, such as `[["tag", []]]`. The client treated that as failure, so it never confirmed the new file and never moved older duplicates to the Rubbish Bin. Success is now any non-negative integer, list, or map. After confirmation, extra copies of the same likes or settings name are moved to the Rubbish Bin.

### Likes not painting

Saved likes could stay empty on screen because the reader painted hearts before the local likes file was applied, or because duplicate MEGA copies were not merged. The reader now applies the saved likes, and startup merges every readable copy.

### Likes not uploading

A like could stay only on the device. Upload waited on the wrong queue, or skipped the upload because an older server copy looked equal. A like is now saved locally at once, uploaded after about two seconds, and flushed when the app goes to the background. The upload compares against the newest server copy.

### Leaked session id in logs

A failed MEGA request included the full request URL, and that URL contained the session id. Diagnostics and error text now redact `sid`, `csid`, `sek`, and key material.

### Other fixes worth knowing

- Startup keeps the splash up until sync finishes or the device is known to be offline, with a wakelock during that sync and during likes uploads.
- The splash status line sits above the phone navigation bar.
- The tree is cached with `sn`, and unchanged likes files are not downloaded again.
- The release APK certificate check accepts both old and new `apksigner` output formats.

## If MEGA changes its API

1. Copy Diagnostics from the failing device.
2. Note the app version, the step name (`prelogin`, `login`, `f`, upload, and so on), and the error code.
3. Compare the reply shape with the current client in `lib/mega/mega_client.dart`.
4. Do not paste a raw MEGA URL into a ticket. It can contain a session id.
5. Fix the client, add a test with a fake MEGA reply, and ship a new release.
6. Until that release exists, the owner can still open cached issues offline. New downloads and like uploads will fail if the API change blocks them.

If MEGA starts rejecting the current login or tree commands, do not keep retrying in a loop. Repeated failed logins can lock or challenge the account.
