#!/usr/bin/env python3
"""HOTLINE magazine layout engine + renderer (design kit edition).

Page order: 1 cover (photo #1) · 2 Call Log (TOC + preview strip) · blocks · optional links page ("Callback Numbers").
  blocks: [{name, set_title, commentary, photos:[{src, caption?, badge?}]}]
  - 2+ photos: full-page intro (commentary on the whole set), then one photo per page at max size,
    no per-photo captions (two landscapes stack on one page only if that makes both bigger).
  - exactly 1 photo: one full page with a "one ring" kicker above and its single caption below.
  - SECTION blocks: dict(section="Section title", commentary="" (optional), photos=[...]) -> a section title page
    (no block name), then the photos one per page. Listed in the Call Log under the section title.
Cover photo: build_issue() writes a split-toned copy (src/cover/<name>-synthwave.jpg) for the cover only; interior photos are never touched.
Display text (Streamster, Wheel Turn) is drawn as SVG outlines by hotline_text.dsp (no font files ship).
Images: every src is written RELATIVE to the output folder (copy photos into OUT/src/ first).
Fonts: the OFL fonts are copied into OUT/fonts/ and loaded with paths relative to index.html, so the output folder
works when opened locally (file://) and when hosted.
All paths are relative to this kit folder; nothing depends on where the kit lives.
"""
import json, shutil, sys
from pathlib import Path

from PIL import Image, ImageOps
import numpy as np
from jinja2 import Environment, FileSystemLoader

ENGINE_DIR = Path(__file__).resolve().parent
KIT_DIR = ENGINE_DIR.parent
sys.path.insert(0, str(ENGINE_DIR))
from hotline_text import dsp, missing_glyphs  # noqa: E402

TEMPLATE = "hotline-template.html"
GRAIN = ENGINE_DIR / "hotline-assets" / "grain.png"
WEB_FONTS = KIT_DIR / "fonts" / "hotline"
WEB_FONT_FILES = ["InstrumentSerif-Regular.ttf", "InstrumentSerif-Italic.ttf", "InterTight-Variable.ttf", "JetBrainsMono-Variable.ttf", "OFL.txt"]

# Edition presets: key -> (footer / browser-tab name, subtitle under the masthead; "" = show the date there)
DEFAULT_TITLE = "Hotline"
EDITIONS = {
    "weekday": ("{title}", ""),
    "saturday": ("{title}: Callback", "Callback"),
    "sunday": ("{title}: Missed Calls", "Missed Calls"),
    "annual": ("{title}: Last Call", "Last Call"),
}
DEFAULT_LABELS = {
    "toc_title": "Call Log",
    "links_title": "Callback Numbers",
    "single_kicker": "one ring",
    "single_note": "one ring",
    "count_word": "calls",
    "count_word_one": "call",
    "cover_note": "on the cover",
    "cover_status": "incoming",
    "toc_status": "recents",
    "links_status": "saved numbers",
    "intro_kicker": "incoming call",
    "section_kicker": "section",
    "preview_caption": "Tonight's callers · preview",
    "toc_col_name": "Caller",
    "links_toc_sub": "Every gallery, one tap away",
}

BX0, BX1, BY0, BY1 = 0.25, 8.25, 0.22, 10.66   # photo area in inches (folio sits under it)
BW, BH = BX1 - BX0, BY1 - BY0
GAP = 0.22
KICK_H, QUIP_H = 0.50, 0.62                    # single-photo page: kicker band above, quip band below


def _fit(a, w, h):
    return (w, w / a) if w / a <= h else (h * a, h)


def _aspect(p, base):
    f = Path(p["src"]); f = f if f.is_absolute() else Path(base) / f
    with Image.open(f) as im:
        w, h = ImageOps.exif_transpose(im).size
    p["aspect"] = w / h


def grade_cover(src, dst, max_w=None):
    """Cover-only synthwave split-tone: purple shadows, magenta mids, a cyan kiss in the highlights.
    Keeps the original resolution unless max_w is set. Processes strips to limit memory use."""
    with Image.open(src) as source:
        im = ImageOps.exif_transpose(source).convert("RGB")
    if max_w and im.width > max_w: im = im.resize((max_w, round(im.height * max_w / im.width)), Image.Resampling.LANCZOS)
    result = Image.new("RGB", im.size)
    rows = max(1, 1000000 // max(1, im.width))
    for y0 in range(0, im.height, rows):
        y1 = min(im.height, y0 + rows)
        a = np.asarray(im.crop((0, y0, im.width, y1))).astype(np.float32)
        a[:, :, 1] = a[:, :, 1] * 0.90 + a[:, :, 0] * 0.04 + a[:, :, 2] * 0.03
        lum = (0.2126 * a[:, :, 0] + 0.7152 * a[:, :, 1] + 0.0722 * a[:, :, 2]) / 255.0
        sh = np.clip(1.0 - lum * 1.6, 0, 1)[:, :, None]
        mid = (1.0 - np.abs(lum - 0.5) * 2.0).clip(0, 1)[:, :, None]
        hi = np.clip((lum - 0.55) * 2.2, 0, 1)[:, :, None]
        a = a * (1 - sh * 0.28) + np.array([58, 16, 92], np.float32) * (sh * 0.28)
        a = a * (1 - mid * 0.10) + np.array([255, 70, 160], np.float32) * (mid * 0.10)
        a = a * (1 - hi * 0.08) + np.array([120, 230, 255], np.float32) * (hi * 0.08)
        a = np.clip(a / 255.0, 0, 1)
        a = np.power(a, 0.95); a = (a - 0.5) * 1.10 + 0.5; a = a * 0.94
        result.paste(Image.fromarray(np.clip(a * 255.0, 0, 255).astype(np.uint8), "RGB"), (0, y0))
    Path(dst).parent.mkdir(parents=True, exist_ok=True)
    result.save(dst, quality=92, subsampling=0, optimize=True)


def _photo_groups(ps):
    i, groups = 0, []
    while i < len(ps):
        p = ps[i]
        if i + 1 < len(ps) and p["aspect"] > 1 and ps[i + 1]["aspect"] > 1:
            q = ps[i + 1]; hh = (BH - GAP) / 2
            area = lambda a, w, h: _fit(a, w, h)[0] * _fit(a, w, h)[1]
            if min(area(p["aspect"], BW, hh), area(q["aspect"], BW, hh)) > min(area(p["aspect"], BW, BH), area(q["aspect"], BW, BH)):
                groups.append([p, q]); i += 2; continue
        groups.append([p]); i += 1
    return groups


def _group_page(g, pno, num):
    page = dict(kind="photos", number=pno, boxes=[])
    if len(g) == 1:
        w, h = _fit(g[0]["aspect"], BW, BH); slots = [(BX0 + (BW - w) / 2, BY0 + (BH - h) / 2, w, h)]
    else:
        hh = (BH - GAP) / 2; slots, y = [], BY0
        for p in g:
            w, h = _fit(p["aspect"], BW, hh); slots.append((BX0 + (BW - w) / 2, y + (hh - h) / 2, w, h)); y += hh + GAP
    for p, (x, y, w, h) in zip(g, slots):
        p["number"] = num; num += 1
        page["boxes"].append(dict(x=x, y=y, w=w, h=h, cap_h=0.0, src=p["src"], number=p["number"],
                                  caption="", badge=p.get("badge", "tr"), cap_pt=12))
    return page, num


def plan_hotline(blocks, base_dir, first_number=2, start_page=3, labels=None):
    """Returns (pages, toc_entries). Numbers photos from first_number (cover is #1)."""
    L = dict(DEFAULT_LABELS, **(labels or {}))
    for b in blocks:
        for p in b["photos"]: _aspect(p, base_dir)
    num, pno, pages, toc = first_number, start_page, [], []
    for b in blocks:
        ps = b["photos"]
        if not ps:
            continue
        first, last = num, num + len(ps) - 1
        rng = f"#{first:02d}" if first == last else f"#{first:02d} – #{last:02d}"
        word = L["count_word"] if len(ps) != 1 else L["count_word_one"]
        toc.append(dict(kind="block", page=pno, name=b.get("name", ""), set_title=b.get("set_title", ""), range=rng,
                        note=L["single_note"] if len(ps) == 1 else f"{len(ps)} {L['count_word']}"))
        if b.get("section"):
            toc[-1] = dict(kind="section", page=pno, name=b["section"], set_title=b.get("tagline", ""), range=rng,
                           note=f"{len(ps)} {word}")
            pages.append(dict(kind="section", number=pno, name=b["section"], commentary=b.get("commentary", ""), count=len(ps), range=rng)); pno += 1
            for g in _photo_groups(ps):
                page, num = _group_page(g, pno, num); pages.append(page); pno += 1
        elif len(ps) >= 2:
            pages.append(dict(kind="intro", number=pno, name=b["name"], set_title=b.get("set_title", ""),
                              commentary=b.get("commentary", ""), count=len(ps), range=rng)); pno += 1
            for g in _photo_groups(ps):
                page, num = _group_page(g, pno, num); pages.append(page); pno += 1
        else:
            p = ps[0]; p["number"] = num; num += 1
            avail = BH - KICK_H - QUIP_H
            w, h = _fit(p["aspect"], BW, avail)
            used = KICK_H + h + QUIP_H; top = BY0 + (BH - used) / 2
            pages.append(dict(kind="photos", number=pno, kicker=b["name"], kicker_set=b.get("set_title", ""), kicker_y=top + 0.08,
                              boxes=[dict(x=BX0 + (BW - w) / 2, y=top + KICK_H, w=w, h=h, cap_h=QUIP_H, src=p["src"],
                                          number=p["number"], caption=p.get("caption", ""), badge=p.get("badge", "tr"), cap_pt=13)]))
            pno += 1
    return pages, toc


def resolve_branding(issue):
    """Fill in masthead, edition names, labels and signature from the issue dict (all optional)."""
    issue = dict(issue)
    title = issue.get("title") or DEFAULT_TITLE
    ed = issue.get("edition_key", "weekday")
    if ed not in EDITIONS:
        raise ValueError(f"unknown edition {ed!r}; choose one of {', '.join(EDITIONS)}")
    name, sub = EDITIONS[ed]
    issue["title"] = title
    issue.setdefault("masthead", title)
    if not issue.get("edition"):
        issue["edition"] = name.format(title=title)
    if issue.get("edition_sub") is None or "edition_sub" not in issue:
        issue["edition_sub"] = sub
    issue["labels"] = dict(DEFAULT_LABELS, **(issue.get("labels") or {}))
    issue["signature"] = issue.get("signature") or ""
    issue["lightbox"] = issue.get("lightbox", True) is not False
    for k in ("line", "time", "date_long", "date_mono"):
        issue[k] = issue.get(k) or ""
    return issue


def display_strings(issue, cover, blocks, links=None):
    """Every string that will be drawn as SVG outlines, with the display font used: [(text, font, where)]."""
    L = issue["labels"]
    out = [(issue["masthead"], "streamster", "masthead title"),
           (issue.get("edition_sub") or issue.get("date_long", ""), "wheelturn", "masthead subtitle / date"),
           (L["toc_title"], "streamster", "labels.toc_title")]
    if links:
        out.append((L["links_title"], "streamster", "labels.links_title"))
    for b in blocks:
        if b.get("section"):
            out.append((b["section"], "streamster", "section title"))
        elif len(b["photos"]) >= 2:
            out.append((b.get("name", ""), "streamster", "block name"))
            if b.get("set_title"): out.append((b["set_title"], "wheelturn", "block set title"))
        elif len(b["photos"]) == 1:
            out.append((b.get("name", ""), "wheelturn", "single-photo block name"))
    return [(t, f, w) for t, f, w in out if t]


def check_display_glyphs(issue, cover, blocks, links=None):
    """Return a list of warnings for display text that uses characters the display fonts don't have."""
    warns = []
    for text, font, where in display_strings(issue, cover, blocks, links):
        miss = missing_glyphs(text, font)
        if miss:
            warns.append(f"{where}: {text!r} uses characters not in the {font} display font: {' '.join(repr(c) for c in miss)} (they will show as '?')")
    return warns


def build_issue(edition, issue, cover, blocks, previews, links, out_dir, toc_sub, toc_note="", pdf=True, png=False, pdf_name=None):
    """Lay out + render into out_dir (any folder). Writes index.html, fonts/, assets/, and optionally issue.pdf and page-NN.png.
    links may be None/{} to skip the links page. Returns (pdf_path or None, page_count)."""
    out = Path(out_dir).resolve()
    (out / "assets").mkdir(parents=True, exist_ok=True)
    shutil.copy(GRAIN, out / "assets" / "grain.png")
    (out / "fonts").mkdir(parents=True, exist_ok=True)
    for fn in WEB_FONT_FILES:
        shutil.copy(WEB_FONTS / fn, out / "fonts" / fn)
    issue = resolve_branding(dict(issue, edition_key=issue.get("edition_key", edition)))
    L = issue["labels"]
    cover = dict(cover)
    _cs = Path(cover["src"]); _cs_abs = _cs if _cs.is_absolute() else out / _cs
    cover["src_graded"] = ("src/cover/" + _cs.stem + "-synthwave.jpg")
    cover.setdefault("obj_pos", "50% 50%")
    cover.setdefault("lines", [])
    grade_cover(_cs_abs, out / cover["src_graded"], max_w=issue.get("cover_max_width"))
    pages, toc = plan_hotline(blocks, out, labels=L)
    total = 1 + sum(len(b["photos"]) for b in blocks)
    last_page = pages[-1]["number"] if pages else 2
    if cover.get("name"):
        toc.insert(0, dict(kind="cover", page=1, name=cover["name"], set_title=cover.get("set_title", ""), range="#01", note=L["cover_note"]))
    has_links = bool(links and links.get("links"))
    if has_links:
        links_page = last_page + 1
        toc.append(dict(kind="links", page=links_page, name=L["links_title"], set_title=links.get("toc_sub", L["links_toc_sub"]), range="links", note=""))
        pages = pages + [dict(kind="links", number=links_page, sub=links.get("sub", ""), sign=links.get("sign", ""), links=links["links"])]
        last_page = links_page
    toc_page = dict(kind="toc", number=2, sub=toc_sub, previews=previews, entries=toc, note=toc_note, total=total, page_count=last_page)
    pages = [toc_page] + pages
    env = Environment(loader=FileSystemLoader(str(ENGINE_DIR)), autoescape=True)
    env.globals["dsp"] = dsp
    html = env.get_template(TEMPLATE).render(issue=issue, cover=cover, pages=pages)
    (out / "index.html").write_text(html, encoding="utf-8")
    pdf_path = None
    if pdf or png:
        pdf_path = render_pdf(out, out / (pdf_name or issue.get("pdf_name") or "issue.pdf"), png=png, write_pdf=pdf)
    summary = dict(title=issue["title"], edition=issue["edition"], pages=last_page, photos=total,
                   toc=[{k: e.get(k) for k in ("page", "name", "set_title", "range", "note")} for e in toc])
    (out / "issue.json").write_text(json.dumps(summary, indent=1, ensure_ascii=False), encoding="utf-8")
    return pdf_path, last_page


def launch_browser(p):
    """Playwright's own Chromium first; fall back to an installed Chrome/Chromium."""
    try:
        return p.chromium.launch(headless=True, args=["--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage"])
    except Exception as first:
        for exe in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
            path = shutil.which(exe)
            if path:
                return p.chromium.launch(executable_path=path, headless=True, args=["--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage"])
        raise RuntimeError("Could not start Chromium. Run: python -m playwright install --with-deps chromium") from first


def render_pdf(out, pdf_path, png=False, write_pdf=True):
    """Open OUT/index.html from disk (file://) in headless Chromium and print it to Letter PDF."""
    from playwright.sync_api import sync_playwright
    out = Path(out).resolve()
    url = (out / "index.html").as_uri()
    with sync_playwright() as p:
        br = launch_browser(p)
        pg = br.new_page(viewport={"width": 816, "height": 1056})
        pg.goto(url, wait_until="networkidle", timeout=120000)
        pg.evaluate("document.fonts.ready"); pg.wait_for_timeout(800)
        if write_pdf:
            pg.pdf(path=str(pdf_path), format="Letter", print_background=True, prefer_css_page_size=True,
                   margin=dict(top="0", right="0", bottom="0", left="0"))
        if png:
            pg.emulate_media(media="print"); pg.wait_for_timeout(400)
            for i, el in enumerate(pg.query_selector_all("section.page"), start=1):
                el.screenshot(path=str(out / f"page-{i:02d}.png"))
        br.close()
    return Path(pdf_path) if write_pdf else None
