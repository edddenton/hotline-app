# Publishing a Hotline issue

The Magazine Design Kit lives in `kit/`. Build from that folder.

## Build

```bash
cd kit
python3 -m pip install -r requirements.txt
python3 make_issue.py --photos /path/to/photos --out /path/to/out --config issue.yaml --single-file
```

`--single-file` writes `out/issue-single-file.html` and `out/issue-single-file.cover.jpg`. Upload both to `/Hotline/issues/<year>/`. Rename them together if you want a different base name, for example `Issue.html` and `Issue.cover.jpg`.

## Config

Set these in `issue.yaml`:

- `studio`, `model`, and `set`, which become the photo ID prefix
- `callback: true` on a Callback issue, which shows **Set as splash** in the lightbox
- `title`, `date`, and optionally `cover` and `blocks`

A Callback issue needs `callback: true`. The other fields have defaults, but photo IDs are only stable when `studio`, `model`, and `set` are set.

Each photo ID is `studio/model/set/NN`, using the magazine photo number.

## Fonts

Display text is drawn from the committed outlines in `kit/engine/hotline-assets/glyphs.json`, so a normal issue build does not need the Hiatus font file. Michroma and the other OFL fonts are in the repo. See `kit/FONTS.md` for sources, licenses, and how to regenerate the outlines.

## Likes and settings files

The app writes only:

- `/Hotline/likes/<year>/<issue base name>.likes.json`
- `/Hotline/app/settings.json`

A likes file stores the shown photo IDs and, for each liked or unliked photo, `liked` and a timestamp. When two devices sync, the shown lists are unioned and the newer timestamp wins for each photo.

`settings.json` stores the magazine `title` and an optional splash pointer: `year`, `issue`, and `photoId`. The photo itself stays inside the issue.
