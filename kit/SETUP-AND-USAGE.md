# Magazine Design Kit: Setup and Usage

This kit contains the **Hotline** magazine design: the HTML/CSS template, the layout engine that arranges photos into pages, the display-text engine, fonts and textures. With it you can turn **any folder of photos** into a magazine issue, for example "take this folder of bird photos and make an issue".

The output is a **self-contained HTML folder** (`index.html` plus its photos, fonts and assets) that opens in any browser, on desktop or phone, straight from disk or from a website. You can optionally also produce a **PDF** and a **single-file HTML** copy.

It contains only design tooling. No photos are included.

---

## 1. Folder map

```
magazine-design-kit/
├── SETUP-AND-USAGE.md          this guide
├── README.md                   short pointer to this guide
├── requirements.txt            Python packages needed
├── make_issue.py               the driver: photo folder -> magazine issue
├── engine/
│   ├── hotline-template.html   the page template (Jinja2): all layout + styling
│   ├── hotline_layout.py       layout engine: plans pages, grades the cover, renders HTML/PDF
│   ├── hotline_text.py         draws display text (titles) as SVG outlines
│   ├── hotline-assets/
│   │   ├── glyphs.json         letter outlines for the two display fonts
│   │   └── grain.png           film-grain texture
│   └── responsive/
│       └── magazine-responsive-layer.css   desktop / tablet / phone behaviour
├── fonts/
│   ├── hotline/                OFL (free) web fonts + OFL.txt license: copied into every output
│   └── fonts-private/          Streamster + Wheel Turn, if present locally. PERSONAL USE ONLY, never publish these files
├── tools/
│   ├── build_glyphs.py         regenerates glyphs.json from the private fonts (needs fonttools)
│   └── inline_single_file.py   packs a built issue into one self-contained .html file
└── examples/
    └── issue.example.yaml      fully commented example config
```

Everything uses paths relative to the kit folder, so the kit works wherever you unpack it.

---

## 2. Prerequisites

- **Python 3.9 or newer** (`python3 --version`).
- Internet access during setup, to download the Python packages and the Chromium browser.
- Chromium is only needed for **PDF** output and for automated screenshots. The HTML issue builds without it.

---

## 3. Setup on a fresh Linux machine

```bash
# 1. Unpack the kit and go into it
unzip Magazine-Design-Kit.zip        # or: python3 -m zipfile -e Magazine-Design-Kit.zip .
cd magazine-design-kit

# 2. Create a virtual environment and install the Python packages
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 3. Install the Chromium browser used for PDFs (skip if you only need HTML)
python -m playwright install --with-deps chromium
```

Notes:
- If `python3 -m venv` fails on Debian/Ubuntu with a message about ensurepip, install it first: `sudo apt install python3-venv`.
- `--with-deps` installs system libraries with apt and may ask for a sudo password. If you can't use sudo, run `python -m playwright install chromium` and, if Chromium then fails to start, ask an admin to install its dependencies.
- If Playwright's Chromium can't be installed at all, the kit falls back to an installed Google Chrome or Chromium automatically.
- macOS / Windows: the same steps work; on Windows activate with `.venv\Scripts\activate`.

Check the install:

```bash
python make_issue.py --help
```

---

## 4. Quickstart (one command)

```bash
python make_issue.py --photos /path/to/birds --out /path/to/out/birds-issue
```

Then open `/path/to/out/birds-issue/index.html` in a browser.

With no config file, the driver:
- uses the **first photo (alphabetical, natural order)** as the cover;
- makes **page 2 the Call Log** (table of contents) with a strip of preview photos;
- groups photos into **blocks by subfolder**: each subfolder of the photo folder becomes one block named after it. Loose photos in the top folder form a block named after the folder. If there are no subfolders, all remaining photos form one block;
- writes **placeholder commentary**, marked `[PLACEHOLDER: ...]`, on block intro pages and single-photo pages, so you can see where text goes;
- leaves out the links page (it only appears if the config lists links).

Supported image types: JPG, PNG, WebP, GIF. BMP and TIFF are converted to JPEG automatically. Photos rotated by camera EXIF data are handled.

Other options:

```bash
python make_issue.py --photos birds --out out/birds --config my-issue.yaml   # with a config file
python make_issue.py --photos birds --out out/birds --pdf                    # also write out/birds/issue.pdf
python make_issue.py --photos birds --out out/birds --png                    # also write one PNG per page
python make_issue.py --photos birds --out out/birds --single-file            # also write out/birds/issue-single-file.html
python make_issue.py --photos birds --out out/birds --title "Bird Weekly"    # change the masthead title
```

---

## 5. Config file reference

Pass a YAML (`.yaml`) or JSON (`.json`) file with `--config`. Every key is optional. Photo paths are relative to the `--photos` folder. See `examples/issue.example.yaml` for a commented copy.

| Key | What it does | Default |
|---|---|---|
| `title` | Masthead text on the cover | `Hotline` |
| `masthead` | Masthead text if it should differ from `title` | same as `title` |
| `edition` | `weekday`, `saturday`, `sunday` or `annual`. Picks the default edition name and subtitle (see below) | `weekday` |
| `edition_name` | Name in the page footers and browser tab | from `title` + `edition` |
| `subtitle` | Text under the masthead. `""` means "show the date" | the date (weekday) |
| `issue_label` | Small label at the top of pages, e.g. `Issue 01` | hidden |
| `signature` | Optional byline under single-photo captions, under the Call Log note, and on the links page | none |
| `sample` | `true` shows a small "Sample" pill on the cover | `false` |
| `date` | `YYYY-MM-DD` | today |
| `date_long`, `date_mono` | Override the long date under the masthead / the small date at the top | derived from `date` |
| `time` | Optional time next to the date on the cover | hidden |
| `labels` | Override built-in labels (see below) | Hotline labels |
| `cover.photo` | Cover photo | first photo |
| `cover.name`, `cover.set_title` | Cover row in the Call Log | empty |
| `cover.obj_pos` | Crop focus, CSS object-position, e.g. `50% 30%` | `50% 50%` |
| `cover.obj_pos_m` | Crop focus on phones/tablets | same as `obj_pos` |
| `cover.lines` | Lines at the bottom of the cover: list of `{who, what, t}` | cover + one line per block |
| `blocks` | List of blocks in page order, or a mapping of folder -> overrides (see below) | automatic by subfolder |
| `captions` | Mapping of photo path (or file name) -> caption. Only shown on single-photo pages | none |
| `toc_sub` | Subtitle under "Call Log" | empty |
| `toc_note` | Note at the bottom of the Call Log | empty |
| `previews` | Preview strip photos on the Call Log (list of paths) | cover + first photo of each block, up to 4 |
| `links` | Links page: `{sub, sign, toc_sub, entries: [{label, url, nums, small}]}` | no links page |
| `lightbox` | Click or tap a photo to open it full-screen (see "Enlarging photos" below). `false` leaves it out | `true` |
| `cover_max_width` | Optional maximum width in pixels for the colour-graded cover image. Interior photos are never resized | omitted: original cover resolution |
| `pdf_name` | PDF file name | `issue.pdf` |

**Edition presets** (the Hotline defaults):

| `edition` | Footer / tab name | Subtitle under the masthead |
|---|---|---|
| `weekday` | Hotline | the date |
| `saturday` | Hotline: Callback | Callback |
| `sunday` | Hotline: Missed Calls | Missed Calls |
| `annual` | Hotline: Last Call | Last Call |

**Labels** you can override under `labels:` (defaults shown):

```yaml
labels:
  toc_title: Call Log                 # heading of the contents page
  links_title: Callback Numbers       # heading of the links page
  single_kicker: one ring             # small label above a single-photo page
  single_note: one ring               # Call Log note for a single-photo block
  count_word: calls                   # "5 calls" in the Call Log and on intro pages
  count_word_one: call
  cover_note: on the cover            # Call Log note for the cover row
  cover_status: incoming              # small status text, cover top
  toc_status: recents                 # small status text, Call Log top
  links_status: saved numbers         # small status text, links page top
  intro_kicker: incoming call         # small status text on block intro pages
  section_kicker: section             # small status text on section title pages
  preview_caption: Tonight's callers · preview
  toc_col_name: Caller                # Call Log column heading
  links_toc_sub: Every gallery, one tap away
```

**Blocks, list form** (sets the order and which photos go where):

```yaml
blocks:
  - folder: songbirds            # all images in <photos>/songbirds (including nested folders)
    name: Songbirds
    set_title: Garden regulars
    commentary: Robins, finches and a very confident wren.
  - folder: .                    # loose photos in the top of the photo folder
    name: Favourites
  - photos: [raptors/owl.jpg]    # explicit list; one photo = a "one ring" page
    name: Owl
    set_title: Night shift
  - section: Field Notes         # section block: a title page, then its photos
    photos: [notes/sketch-1.jpg, notes/sketch-2.jpg]
    commentary: Optional text on the section title page.
```

A photo used as the cover is left out of its block automatically (in a `photos:` list, just don't list it).

**Blocks, mapping form** (keep the automatic subfolder blocks, just rename or describe them):

```yaml
blocks:
  songbirds: {name: Songbirds, set_title: Garden regulars, commentary: "..."}
  .: {name: Favourites}
```

### Full example

```yaml
title: Hotline
edition: weekday
issue_label: Issue 01
signature: ""
date: 2026-04-12
lightbox: true

cover:
  photo: songbirds/robin.jpg
  name: Robin
  set_title: Morning visitor
  obj_pos: 50% 40%
  lines:
    - {who: Robin, what: On the cover, first light, t: "#01"}
    - {who: Songbirds, what: Garden regulars, t: "5 photos"}

blocks:
  - folder: songbirds
    name: Songbirds
    set_title: Garden regulars
    commentary: Robins, finches and a very confident wren, photographed over one week.
  - folder: waterbirds
    name: Waterbirds
    set_title: Down by the lake
    commentary: Herons, ducks and a swan at dawn.
  - photos: [raptors/owl.jpg]
    name: Owl
    set_title: Night shift

captions:
  raptors/owl.jpg: A tawny owl on the fence post, just after sunset.

toc_sub: Who showed up this week.

links:
  sub: More photos and notes.
  entries:
    - {label: Bird journal, url: "https://example.com/journal", nums: "#02 - #06"}
```

---

## 6. How the layout works

Page order:

1. **Cover**: full-bleed cover photo with the masthead on top and up to about 5 cover lines at the bottom. The cover photo is **#01**.
2. **Call Log** (contents): a strip of preview photos, then one row per block with its starting page, name, set title, photo range and count.
3. **Blocks**, in order. Each block is one of:
   - **2 or more photos**: a full-page **intro** with the block name, set title, commentary and photo range, then **one photo per page** at maximum size. Photos on these pages have no captions.
   - **Exactly 1 photo**: a single **"one ring"** page: the kicker "one ring", the block name and set title above the photo, and the photo's caption below it.
   - **Section block** (`section:` in the config): a section title page (section name, optional commentary), then its photos one per page.
4. **Links page** ("Callback Numbers"), only if the config lists links.

Other rules:
- **Landscape stacking:** two landscape photos that follow each other in a block are stacked on one page, but only when that makes both of them bigger than each would be alone.
- **Cover grading:** the cover photo gets a synthwave split-tone colour grade (purple shadows, magenta mids, a touch of cyan in the highlights), saved as `src/cover/<name>-synthwave.jpg`. Interior photos are never tinted or filtered. The graded cover keeps the original resolution unless `cover_max_width` is set.
- **Photo numbers:** the cover is #01, and interior photos are numbered from #02 in page order.
- **Page numbers** in the footer look like a call timer (`pg 00:03`).

---

## 7. Customizing

### Masthead and display text (glyph limits)
The masthead, Call Log heading, block names, set titles and links heading are **drawn as SVG outlines** from `engine/hotline-assets/glyphs.json`. They are not loaded as fonts. The outlines cover:
- Streamster (masthead, headings, block names): printable ASCII, Latin-1 letters (À–ÿ), and `– — ‘ ’ “ ”`. No `•` or `…`.
- Wheel Turn (subtitle/date, set titles, single-photo names): the same plus `•` and `…`.

If a title uses a character that isn't there, the build prints a `WARNING` and that character shows as `?`. To add characters or switch display fonts, put the font files in `fonts/hotline-private/` (or edit `FONTS` in `tools/build_glyphs.py`), add the characters to `CHARS`, then run:

```bash
pip install fonttools
python tools/build_glyphs.py
```

Only the outlines end up in the output. The font files themselves are never copied into an issue.

### Fonts
Small text uses the OFL fonts in `fonts/hotline/`: Inter Tight (body), Instrument Serif (names, commentary, captions) and JetBrains Mono (labels, numbers). They are copied to `OUT/fonts/` and loaded with relative paths, so they work locally and when hosted. To swap one, replace the file and update the matching `@font-face` rule at the top of `engine/hotline-template.html`.

**License note:** Streamster and Wheel Turn are personal-use fonts (see `fonts/hotline-private/DO-NOT-PUBLISH.txt`). Keep them private and don't upload them to a public website. The OFL fonts may be redistributed with their `OFL.txt`.

### Colors
The palette is a set of CSS variables near the top of `engine/hotline-template.html`, inside `@layer edition { :root { ... } }`:

```css
--night --midnight --plum --violet
--pink --pink-hot --pink-soft --pink-dim
--cyan --cyan-soft --cyan-dim
--orange --sun
--chrome --haze --smoke
```

Some decorative SVGs (the sun, triangles, floor grid) and a few gradients use literal hex colors, and the cover colour grade is defined in `grade_cover()` in `engine/hotline_layout.py`. Search the template for hex codes such as `#FF2E93` to find them.

---

## 8. Responsive behaviour

`engine/responsive/magazine-responsive-layer.css` is included last in the template's stylesheet and only affects screens (never the PDF):

| Width | What happens |
|---|---|
| Desktop, 1000px and up | The real Letter page, centered, scaling fluidly with the window. |
| Tablet, 600–999px | Pages reflow into a scrolling layout. Photo pages go 2-up. |
| Phone, 599px and under | One column. Photos are full width and nothing scrolls sideways. |

The template follows the layer's rules: a viewport tag, edition CSS in `@layer edition`, sizes in `rem` (1in = 6rem), print page size only inside `@media print`, relative image paths, and layout geometry passed only through inline CSS custom properties.

---

### Enlarging photos (lightbox)
Every issue includes a built-in lightbox by default. Its CSS and JavaScript are inside `index.html`, so it needs no extra files or internet connection. It works when the issue is opened from disk (`file://`), when it is hosted, and in the single-file HTML copy.

- Click or tap the **cover photo** or any **interior photo** to open it full-screen. The photo is scaled to fit the screen on a dark backdrop, using the same image file as the page. Photos can also be focused with Tab and opened with Enter or Space.
- The preview thumbnails on the contents page also open the corresponding photo. The masthead, grain and other decorations do not.
- **Next / previous:** the Left and Right arrow keys, the on-screen arrow buttons, or a swipe left or right on a phone or tablet, while the photo is fitted to the screen. The counter shows the position, e.g. `3 / 13`, and the photo's caption appears if it has one.
- **Zoom on a phone or tablet:** pinch with two fingers to zoom around the point between them. Double-tap to switch between the fitted photo and its original size. When zoomed, drag with one finger to move around the photo.
- **Zoom on a computer:** click or double-click the photo to switch between fit and original size. Use the mouse wheel or a trackpad pinch to zoom around the pointer, and drag to move around a zoomed photo. The `+` and `-` keys zoom in and out, and `0` resets the zoom. The magnifier button at the top also toggles zoom.
- **Open original:** the link at the top of the viewer opens the full image in a new tab. In a single-file issue it uses the embedded image data.
- Zoom resets when you change photos or close the viewer.
- **Close:** Esc, a click or tap on the dark backdrop while the photo is fitted to the screen, or the × button. The page stays where it was, and focus returns to the photo.
- The lightbox never appears in print or PDF output.

To turn it off, add this to the config:

```yaml
lightbox: false
```

Rebuild older issues to add the lightbox to them.

## 9. PDF

```bash
python make_issue.py --photos birds --out out/birds --pdf
```

This writes `out/birds/issue.pdf`, Letter size, one magazine page per PDF page. It needs Playwright and Chromium (setup step 3). Note that PDFs of this design can look worse than the HTML in some viewers; the HTML folder is the best-looking version.

---

## 10. Single-file HTML for local keeping

To keep an issue as **one file** with all images and fonts embedded:

```bash
python make_issue.py --photos birds --out out/birds --single-file
# or, for an issue that is already built:
python tools/inline_single_file.py out/birds/index.html out/birds/issue-single-file.html
```

The result opens in any browser from disk. It is roughly a third larger than the folder because of base64 encoding. Both the HTML folder and the single-file copy keep the original pixel dimensions of every photo by default. JPG, PNG, WebP and GIF photos are copied unchanged; BMP and TIFF photos are converted to JPEG at the same dimensions. The cover is re-saved with its colour grade, also at the original dimensions. To make a smaller cover image only, set `cover_max_width: 2300` (or another width) in the config.

---

## 11. Troubleshooting

| Problem | Fix |
|---|---|
| `ModuleNotFoundError: jinja2` (or PIL, numpy, markupsafe) | Activate the venv (`source .venv/bin/activate`) and run `pip install -r requirements.txt`. |
| `PyYAML is not installed` | `pip install pyyaml`, or use a JSON config. |
| `Could not start Chromium` / `Executable doesn't exist` | `python -m playwright install --with-deps chromium`. |
| Chromium fails with missing shared libraries (`libnss3`, `libatk`...) | `python -m playwright install-deps chromium` (needs sudo), or install Google Chrome. |
| Fonts don't load (text looks like a default font) | Keep `OUT/fonts/` next to `index.html`. If you host the issue, upload the whole folder, including `fonts/`, `src/` and `assets/`. |
| A title shows `?` | The character isn't in the display font. See "Masthead and display text" above. |
| `No images found` | Check the folder path and file extensions. Hidden files (starting with ".") are skipped. |
| `Cover photo not found` / `Photo not found` | Paths in the config are relative to the `--photos` folder. |
| Photos appear sideways | Rare formats without EXIF orientation. Rotate the file itself before building. |
| Too many Call Log rows | The contents page tightens automatically for 9+, 13+ and 19+ entries, but very long lists can overflow the page. Split into fewer blocks. |

---

## 12. Instructions for a bot

Copy, paste and fill in:

```
Use the magazine design kit in <path-to>/magazine-design-kit to turn the photos in <folder> into an issue titled "<TITLE>".
1. Read SETUP-AND-USAGE.md in the kit. If the kit isn't set up yet, follow section 3 (venv, pip install -r requirements.txt, playwright install).
2. Look at the photo folder. If it has subfolders, each becomes a block. Otherwise all photos form one block.
3. Write a config file (YAML or JSON) based on examples/issue.example.yaml: set title, date and issue_label, choose a cover photo,
   and give each block a name, a set title and short commentary. Replace every [PLACEHOLDER] text. Leave signature empty unless asked.
4. Run: python make_issue.py --photos <folder> --out <output-folder> --config <config> [--pdf if asked]
5. Check the result: open <output-folder>/index.html, make sure every image loads, there are no WARNING lines about missing glyphs,
   and no [PLACEHOLDER] text remains. Report the output path.
Do not edit the engine files unless a design change is requested; branding is set in the config.
```
