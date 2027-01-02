# Publishing guide

This is the procedure for building one Hotline issue and putting it on MEGA. It is written so a person or a bot with no earlier context can follow it.

Do not upload anything unless the owner asked for that upload. A local build is enough to check the files.

## What you need

- This repository, including the `kit/` folder.
- Python 3.9 or newer. `python3 --version` should print that.
- The kit's Python packages.
- A folder of photos for the issue. JPG, PNG, WebP, and GIF work. BMP and TIFF are converted.
- For an upload: the owner's MEGA account, using the MEGA website or MEGAcmd. Do not put the MEGA password in the repository or in a chat log.

A normal HTML issue does not need the Hiatus font file. The letter outlines are already in `kit/engine/hotline-assets/glyphs.json`. PDF output needs Playwright and Chromium. The app itself uses the single-file HTML, not the PDF.

## One-time setup

From the repository root:

```bash
cd kit
python3 -m pip install -r requirements.txt
python3 make_issue.py --help
```

If `python3 -m pip install` fails because the system Python is locked, or `make_issue.py` says a package is missing, create a virtual environment first:

```bash
cd kit
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

On Windows, activate with `.venv\Scripts\activate`.

## Photo IDs

Every photo in an issue gets a stable ID:

`<Studio>/<Model>/<Set>/<NN>`

- `Studio`, `Model`, and `Set` come from the issue config.
- `NN` is the magazine photo number, starting at `01` for the cover, then `02`, `03`, and so on in page order.
- A slash inside one of those names is turned into a hyphen, so the ID stays four parts.

Example: `Lavish/Paisley/Morning Photo Shoot/01`

Likes are stored against these IDs. If you rebuild an issue and change studio, model, set, or photo order, old likes will no longer match. Keep those three names stable for a published set.

## Issue config

Create a YAML file for the issue. Every kit key is optional, but a Hotline issue should set these:

```yaml
title: Hotline
studio: Lavish
model: Paisley
set: Morning Photo Shoot
date: 2027-01-01
callback: false
last_call: false
```

- `studio`, `model`, and `set` build the photo ID prefix and the library title.
- The library title written to the sidecar is `<Model> - <Set Title>`, for example `Paisley - Morning Photo Shoot`.
- `date` is `YYYY-MM-DD`. The library sorts by this date.
- `callback: true` marks a Callback issue. Only then does the reader offer **Set as splash**.
- `last_call: true` marks a Last Call, the annual best-of. If `edition` is `annual` and `last_call` is omitted, the kit marks the issue as a Last Call. A Last Call is not a Callback, so it cannot set the splash unless `callback` is also true.
- `blind_pick` is the Blind Pick photo. Use the photo number, such as `04`, or the full photo ID. It is required on a Callback or Last Call issue that ends with a Blind Pick. The kit refuses `blind_pick` on any other issue.
- `title: Hotline` is the magazine masthead. It is not the library title.

## Issue markers

The builder writes these markers. The app reads them from the HTML, and from the sidecar when the HTML marker is missing.

| Marker | When it applies | HTML | Sidecar |
| --- | --- | --- | --- |
| Callback | Saturday Callback issue. Ed picks 4 photos. Only this issue can set the splash. | `var callback = true;` | `"callback": true` |
| Last Call | Annual best-of, published after each Dec 26. Repeats of earlier photos do not count again in the taste profile. | `var lastCall = true;` | `"lastCall": true` |
| Blind Pick | Callback and Last Call issues that end with the curator bot's Blind Pick photo. | `var blindPick = "<photoId>";` | `"blindPick": "<photoId>"` |

A weekday issue leaves `callback` and `lastCall` false and omits `blindPick`. Do not put a Blind Pick marker on a weekday issue.

A commented example of the other kit options is `kit/examples/issue.example.yaml`. Photo paths in the config are relative to the `--photos` folder.

If `studio`, `model`, or `set` is omitted, the kit falls back to `Hotline`, `Unknown`, and the photo folder name. Do not publish an issue with those fallbacks. Set all three.

## Build

From `kit/`:

```bash
python3 make_issue.py --photos /path/to/photos --out /path/to/out --config /path/to/issue.yaml --single-file
```

`--single-file` is required for the app. It writes the three files the app uses, inside the output folder:

- `issue-single-file.html`
- `issue-single-file.cover.jpg`
- `issue-single-file.meta.json`

The build also writes a browsable folder issue (`index.html` and supporting files). The app does not use that folder copy.

If the build stops with `jinja2.exceptions.TemplateSyntaxError: Missing end of comment tag`, the kit template has a CSS `{#` that Jinja reads as a comment. In CSS, write `{ #hl-lightbox` with a space after the brace. Use the current `kit/engine/hotline-template.html` from this repository. That template includes the 1.1 tag tray.

Check the sidecar before upload. It should look like:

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
  "photoCount": 4
}
```

`photoCount` includes the cover.

## Name the files

Rename the three single-file outputs so they share one base name:

`<Model> - <Set Title>.html`
`<Model> - <Set Title>.cover.jpg`
`<Model> - <Set Title>.meta.json`

Example:

- `Paisley - Morning Photo Shoot.html`
- `Paisley - Morning Photo Shoot.cover.jpg`
- `Paisley - Morning Photo Shoot.meta.json`

The app pairs files by that shared base name. If the three names do not match, the cover or the sidecar will be ignored.

The year is not part of the file name. The year is the MEGA folder.

## Upload to MEGA

Upload the three files to:

`/Hotline/issues/<year>/`

Example: `/Hotline/issues/2027/`

The year folder must already exist, or you must create it. The app lists year folders under `/Hotline/issues/`.

### MEGA website

1. Sign in at [https://mega.nz](https://mega.nz).
2. Open Cloud Drive, then `Hotline`, then `issues`, then the year folder.
3. If a file with the same name is already there, move that old file to the Rubbish Bin first. Do not leave two files with the same name.
4. Upload the `.html`, `.cover.jpg`, and `.meta.json` files.
5. Confirm the year folder shows exactly one of each name.

### MEGAcmd

```bash
mega-mkdir -p /Hotline/issues/2027
mega-ls /Hotline/issues/2027
```

If the same name is already listed, move the old file to the Rubbish Bin before uploading the replacement:

```bash
mega-mv "/Hotline/issues/2027/Paisley - Morning Photo Shoot.html" /rubbish
mega-put "Paisley - Morning Photo Shoot.html" /Hotline/issues/2027/
```

Do the same for the cover and the sidecar. Then list the folder again and confirm there is one copy of each name.

Replacing a file means moving the old one to the Rubbish Bin first. Never upload a second copy beside the old one. Duplicate names make the app guess, and likes or settings cleanup then has extra work to do.

The app itself writes likes files, `settings.json`, and the derived taste profile. It does not upload issues, and it does not write `tags.json`.

## Likes files

The app writes likes to:

`/Hotline/likes/<year>/<base>.likes.json`

`<base>` is the issue file name without `.html`. For the example above:

`/Hotline/likes/2027/Paisley - Morning Photo Shoot.likes.json`

A 1.0 file looks like:

```json
{
  "issue": "Paisley - Morning Photo Shoot",
  "year": "2027",
  "shown": [
    "Lavish/Paisley/Morning Photo Shoot/01",
    "Lavish/Paisley/Morning Photo Shoot/02"
  ],
  "likes": {
    "Lavish/Paisley/Morning Photo Shoot/02": {"liked": true, "ts": 1798820000000}
  }
}
```

- `shown` is every photo ID that appeared in the issue.
- `likes` records photos the owner liked or unliked.
- `liked` is true or false.
- `ts` is the time of that choice, in milliseconds.

A 1.1 file can also contain `callback` and `lastCall`, and each likes entry can contain `tags` and `negatives`. The full schema is in [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

When two copies disagree, the shown lists are combined and the newer like `ts` wins for each photo. Each tag keeps its own newer timestamp.

### Reading likes for curation

A bot or helper may read likes to learn what the owner liked. Likes, tags, and the taste profile are read-only. The full reading guide is [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md).

- Prefer `/Hotline/app/taste-profile.json` and `taste-profile.md` when they exist. They are rebuilt by the app from likes and tags.
- If the profile is missing, download and read the `.likes.json` files.
- Treat `liked: true` as a like, and `liked: false` as an unlike.
- A 1.1 likes entry may also contain `tags` and `negatives`. Each choice has `on` and `ts`, and may have `details`.
- Tag meanings live in `/Hotline/app/tags.json`, or in the app defaults if that file is missing.
- Use `shown` to see which photos were in the issue. An unliked photo in `shown` is a weak signal, not a tagged dislike.
- Newly built issues include the tag tray. The app also adds the tray to older issues when they are opened in Hotline 1.1.
- Never edit, replace, merge, or delete a likes file.
- Never upload a likes file.

If a likes file looks wrong, report it. Do not "fix" it.

## Settings file

The app writes:

`/Hotline/app/settings.json`

It stores the magazine title, a timestamp, and optionally the splash pointer:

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

The splash photo itself stays inside the issue. The settings file only points at it.

Do not edit `settings.json` unless the owner asked you to clear or change the splash. If more than one `settings.json` exists, leave the cleanup to the app, or move the older copies to the Rubbish Bin only after the owner confirms which copy is current.

## After upload

Open Hotline, refresh the library, and confirm:

- the issue appears in the correct year
- the title is `<Model> - <Set Title>`
- the cover shows
- the issue opens
- a Callback issue offers **Set as splash**, and a normal issue does not
