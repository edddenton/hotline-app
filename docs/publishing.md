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

`issue.yaml` can set:

- `studio`, `model`, and `set`, which become the photo ID prefix
- `callback: true` to show **Set as splash** in the lightbox
- the existing title, date, cover, and block fields

Each photo ID is `studio/model/set/NN`, using the magazine photo number.

## Fonts

OFL fonts in `kit/fonts/hotline/` may be redistributed with `OFL.txt`.

Streamster and Wheel Turn are personal-use fonts. They are not in this repository. Issue builds do not need them, because display text is drawn from `kit/engine/hotline-assets/glyphs.json`. To regenerate those outlines, put the two font files in `kit/fonts-private/` and run `python3 tools/build_glyphs.py`.

## Likes and settings files

The app writes only:

- `/Hotline/likes/<year>/<issue base name>.likes.json`
- `/Hotline/app/settings.json`

A likes file stores the shown photo IDs and, for each liked or unliked photo, `liked` and a timestamp. When two devices sync, the shown lists are unioned and the newer timestamp wins for each photo.

`settings.json` stores the magazine `title` and an optional splash pointer: `year`, `issue`, and `photoId`. The photo itself stays inside the issue.
