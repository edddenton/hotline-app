#!/usr/bin/env python3
"""Build a magazine issue in the Hotline design from a folder of photos.

    python make_issue.py --photos <folder> --out <output-folder> [--config issue.yaml|json] [--pdf]

With only --photos and --out you get a complete issue:
  * cover = the first photo (alphabetical), or the one named in the config
  * page 2 = Call Log (table of contents) with a preview strip
  * photos grouped into blocks by subfolder name, if the photo folder has subfolders;
    otherwise one block named after the photo folder
  * placeholder commentary, clearly marked [PLACEHOLDER ...], to replace in the config
The output folder is self-contained: index.html + src/ + fonts/ + assets/. Open index.html in any browser.
See SETUP-AND-USAGE.md for the config file reference.
"""
import argparse, datetime, json, re, shutil, sys
from pathlib import Path

KIT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(KIT_DIR / "engine"))

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".tif", ".tiff"}
PLACEHOLDER = "[PLACEHOLDER: replace this commentary in the config]"
PLACEHOLDER_CAPTION = "[PLACEHOLDER: replace this caption in the config]"


def natural_key(s):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", str(s))]


def is_image(p):
    return p.is_file() and p.suffix.lower() in IMAGE_EXTS and not p.name.startswith(".")


def pretty(name):
    name = re.sub(r"[_\-]+", " ", str(name)).strip()
    return name[:1].upper() + name[1:] if name else name


def load_config(path):
    if not path:
        return {}
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    if p.suffix.lower() in (".yaml", ".yml"):
        try:
            import yaml
        except ImportError:
            sys.exit("PyYAML is not installed. Run: pip install pyyaml   (or use a .json config)")
        data = yaml.safe_load(text) or {}
    else:
        data = json.loads(text)
    if not isinstance(data, dict):
        sys.exit(f"Config {p} must be a mapping (key: value).")
    return data


def list_photos(folder):
    """Return (loose photos in folder, {subfolder name: [photos...]}) with paths relative to folder."""
    loose = sorted([p for p in folder.iterdir() if is_image(p)], key=lambda p: natural_key(p.name))
    subs = {}
    for d in sorted([d for d in folder.iterdir() if d.is_dir() and not d.name.startswith(".")], key=lambda d: natural_key(d.name)):
        pics = sorted([p for p in d.rglob("*") if is_image(p)], key=lambda p: natural_key(p.relative_to(folder).as_posix()))
        if pics:
            subs[d.name] = pics
    return loose, subs


def safe_name(rel):
    return re.sub(r"[^A-Za-z0-9._/-]+", "_", rel)


class Copier:
    """Copies source photos into OUT/src/ (keeping subfolder structure) and converts formats browsers can't show."""
    def __init__(self, photos, out):
        self.photos, self.out, self.map = photos, out, {}

    def rel(self, path):
        p = Path(path)
        if not p.is_absolute():
            p = self.photos / p
        p = p.resolve()
        if not p.is_file():
            sys.exit(f"Photo not found: {path}")
        if p in self.map:
            return self.map[p]
        try:
            rel = p.relative_to(self.photos.resolve()).as_posix()
        except ValueError:
            rel = p.name
        rel = safe_name(rel)
        dst = self.out / "src" / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        from PIL import Image, ImageOps
        with Image.open(p) as im:
            fmt = (im.format or "").upper()
            if fmt in ("JPEG", "PNG", "WEBP", "GIF") and p.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp", ".gif"):
                shutil.copy2(p, dst)
            else:  # bmp/tiff etc: convert to JPEG so every browser can show it
                dst = dst.with_suffix(".jpg")
                ImageOps.exif_transpose(im).convert("RGB").save(dst, quality=92)
        r = dst.relative_to(self.out).as_posix()
        self.map[p] = r
        return r


def photo_entry(item, copier, captions):
    """item: a path or {file, caption, badge}. captions: dict keyed by path relative to the photo folder."""
    if isinstance(item, dict):
        f = item.get("file") or item.get("src")
        e = {"src": copier.rel(f)}
        if item.get("caption"): e["caption"] = str(item["caption"])
        if item.get("badge"): e["badge"] = item["badge"]
    else:
        f = item
        e = {"src": copier.rel(f)}
    key = str(f).replace("\\", "/")
    if "caption" not in e and key in captions:
        e["caption"] = str(captions[key])
    if "caption" not in e:
        name = Path(key).name
        for k, v in captions.items():
            if Path(k).name == name:
                e["caption"] = str(v); break
    e["_key"] = key
    return e


def resolve_cover(cfg_cover, photos, loose, subs):
    if cfg_cover:
        p = Path(cfg_cover)
        p = p if p.is_absolute() else photos / p
        if not p.is_file():
            sys.exit(f"Cover photo not found: {cfg_cover}")
        return p
    if loose:
        return loose[0]
    for pics in subs.values():
        return pics[0]
    sys.exit(f"No images found in {photos}")


def auto_blocks(photos, loose, subs, cover):
    cover = cover.resolve()
    blocks = []
    rest = [p for p in loose if p.resolve() != cover]
    if subs:
        if rest:
            blocks.append(dict(name=pretty(photos.name), photos=rest))
        for name, pics in subs.items():
            pics = [p for p in pics if p.resolve() != cover]
            if pics:
                blocks.append(dict(name=pretty(name), photos=pics, folder=name))
    else:
        if rest:
            blocks.append(dict(name=pretty(photos.name), photos=rest))
    return blocks


def config_blocks(cfg, photos, loose, subs, cover):
    """Blocks from the config. Each block: {folder | photos: [...], name, set_title, commentary, section, tagline}."""
    blocks = []
    auto = auto_blocks(photos, loose, subs, cover)
    by_folder = {b.get("folder"): b for b in auto}
    for spec in cfg:
        if isinstance(spec, str):
            spec = {"folder": spec}
        b = {}
        if spec.get("photos"):
            pics = list(spec["photos"])
        elif spec.get("folder") is not None:
            f = spec["folder"]
            if f in (".", ""):
                pics = [p for p in loose if p.resolve() != cover.resolve()]
            else:
                d = photos / f
                if not d.is_dir():
                    sys.exit(f"Block folder not found: {d}")
                pics = sorted([p for p in d.rglob("*") if is_image(p)], key=lambda p: natural_key(p.relative_to(photos).as_posix()))
                if spec.get("include_cover") is not True:
                    pics = [p for p in pics if p.resolve() != cover.resolve()]
            b["folder"] = f
        else:
            sys.exit(f"Each block needs 'folder' or 'photos': {spec}")
        b["photos"] = pics
        if spec.get("section"):
            b["section"] = str(spec["section"])
        b["name"] = str(spec.get("name") or (pretty(spec.get("folder")) if spec.get("folder") not in (None, ".", "") else pretty(photos.name)))
        for k in ("set_title", "commentary", "tagline"):
            if spec.get(k) is not None:
                b[k] = str(spec[k])
        blocks.append(b)
    # folder overrides: if config lists blocks by folder, folders not listed are left out on purpose
    return blocks


def apply_block_overrides(blocks, cfg_blocks):
    """When blocks are auto-detected, allow per-folder overrides keyed by folder name."""
    if not isinstance(cfg_blocks, dict):
        return blocks
    for b in blocks:
        key = b.get("folder", ".")
        o = cfg_blocks.get(key) or cfg_blocks.get(b["name"])
        if isinstance(o, dict):
            for k in ("name", "set_title", "commentary", "section", "tagline"):
                if o.get(k) is not None:
                    b[k] = str(o[k])
    return blocks


def fmt_dates(cfg):
    d = cfg.get("date")
    if d:
        if isinstance(d, (datetime.date, datetime.datetime)):
            dt = d if isinstance(d, datetime.date) else d.date()
        else:
            dt = datetime.date.fromisoformat(str(d))
    else:
        dt = datetime.date.today()
    long = cfg.get("date_long") or f"{dt.strftime('%B')} {dt.day}, {dt.year}"
    mono = cfg.get("date_mono") or dt.strftime("%a %d %b %Y")
    return long, mono


def write_issue_meta(destination, *, date, title, magazine, studio, model, set_name, callback, last_call, photo_count, blind_pick=""):
    payload = {
        "date": date,
        "title": title,
        "magazine": magazine,
        "studio": studio,
        "model": model,
        "set": set_name,
        "callback": bool(callback),
        "lastCall": bool(last_call),
        "photoCount": int(photo_count),
    }
    if blind_pick:
        payload["blindPick"] = blind_pick
    destination.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")


def write_cover_jpeg(source, destination):
    from PIL import Image
    image = Image.open(source).convert("RGB")
    width = 600
    if image.width > width:
        height = max(1, round(image.height * width / image.width))
        image = image.resize((width, height), Image.Resampling.LANCZOS)
    quality = 82
    destination.parent.mkdir(parents=True, exist_ok=True)
    while quality >= 40:
        image.save(destination, "JPEG", quality=quality, optimize=True)
        if destination.stat().st_size <= 60_000 or quality == 40:
            break
        quality -= 8


def main(argv=None):
    ap = argparse.ArgumentParser(description="Build a magazine issue in the Hotline design from a folder of photos.")
    ap.add_argument("--photos", required=True, help="folder of photos (subfolders become blocks)")
    ap.add_argument("--out", required=True, help="output folder (created; index.html goes here)")
    ap.add_argument("--config", help="optional issue config (.yaml/.yml/.json)")
    ap.add_argument("--pdf", action="store_true", help="also write OUT/issue.pdf (needs Playwright + Chromium)")
    ap.add_argument("--png", action="store_true", help="also write one PNG per page (OUT/page-NN.png)")
    ap.add_argument("--single-file", action="store_true", help="also write OUT/issue-single-file.html with everything embedded")
    ap.add_argument("--title", help="masthead title (overrides config)")
    args = ap.parse_args(argv)

    from hotline_layout import build_issue, check_display_glyphs, resolve_branding, EDITIONS

    photos = Path(args.photos).resolve()
    if not photos.is_dir():
        sys.exit(f"Photo folder not found: {photos}")
    out = Path(args.out).resolve()
    cfg = load_config(args.config)
    loose, subs = list_photos(photos)
    if not loose and not subs:
        sys.exit(f"No images found in {photos} (looked for {', '.join(sorted(IMAGE_EXTS))})")

    cover_cfg = cfg.get("cover") or {}
    if isinstance(cover_cfg, str):
        cover_cfg = {"photo": cover_cfg}
    cover_path = resolve_cover(cover_cfg.get("photo"), photos, loose, subs)

    if isinstance(cfg.get("blocks"), list):
        blocks = config_blocks(cfg["blocks"], photos, loose, subs, cover_path)
    else:
        blocks = auto_blocks(photos, loose, subs, cover_path)
        blocks = apply_block_overrides(blocks, cfg.get("blocks"))

    out.mkdir(parents=True, exist_ok=True)
    copier = Copier(photos, out)
    captions = {str(k).replace("\\", "/"): v for k, v in (cfg.get("captions") or {}).items()}

    numbers = {}   # output src -> photo number
    n = 2
    final_blocks = []
    for b in blocks:
        entries = [photo_entry(x, copier, captions) for x in b["photos"]]
        if not entries:
            continue
        nb = {k: v for k, v in b.items() if k not in ("photos", "folder")}
        nb["photos"] = entries
        if len(entries) >= 2 and not nb.get("section") and not nb.get("commentary"):
            nb["commentary"] = PLACEHOLDER
        if len(entries) == 1 and not entries[0].get("caption") and not nb.get("section"):
            entries[0]["caption"] = PLACEHOLDER_CAPTION
        final_blocks.append(nb)
        for e in entries:
            numbers[e["src"]] = n; n += 1

    cover_src_copy = copier.rel(cover_path)
    ext = Path(cover_src_copy).suffix
    cover_dst = out / "src" / "cover" / ("cover" + ext)
    cover_dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(out / cover_src_copy, cover_dst)
    numbers[cover_src_copy] = 1

    # cover lines (bottom of the cover): config, else one line per block
    if cover_cfg.get("lines") is not None:
        lines = [dict(who=str(c.get("who", "")), what=str(c.get("what", "")), t=str(c.get("t", ""))) for c in cover_cfg["lines"]]
    else:
        lines = [dict(who=str(cover_cfg.get("name") or "Cover"), what=str(cover_cfg.get("set_title") or "[PLACEHOLDER: cover line]"), t="#01")]
        for b in final_blocks:
            cnt = len(b["photos"])
            lines.append(dict(who=b.get("section") or b.get("name", ""), what=b.get("set_title", ""), t=f"{cnt} photo" + ("" if cnt == 1 else "s")))
        lines = lines[:5]
    cover = dict(src=cover_dst.relative_to(out).as_posix(), number=1, lines=lines,
                 name=str(cover_cfg.get("name") or ""), set_title=str(cover_cfg.get("set_title") or ""),
                 obj_pos=cover_cfg.get("obj_pos", "50% 50%"))
    if cover_cfg.get("obj_pos_m"):
        cover["obj_pos_m"] = cover_cfg["obj_pos_m"]

    # preview strip on the Call Log page: config list, else cover + first photo of each block
    if cfg.get("previews"):
        previews = []
        for p in cfg["previews"]:
            src = copier.rel(p["file"] if isinstance(p, dict) else p)
            previews.append(dict(src=src, obj_pos=(p.get("obj_pos") if isinstance(p, dict) else None) or "50% 30%", number=numbers.get(src, 1)))
    else:
        picks = [cover_src_copy] + [b["photos"][0]["src"] for b in final_blocks]
        seen, previews = set(), []
        for s in picks:
            if s not in seen:
                seen.add(s); previews.append(dict(src=s, obj_pos="50% 30%", number=numbers.get(s, 1)))
        previews = previews[:4]

    links_cfg = cfg.get("links")
    links = None
    if links_cfg:
        if isinstance(links_cfg, list):
            links_cfg = {"entries": links_cfg}
        entries = [dict(label=str(e.get("label", "")), url=str(e.get("url", "#")), nums=str(e.get("nums", "")),
                        **({"small": str(e["small"])} if e.get("small") else {})) for e in links_cfg.get("entries", [])]
        if entries:
            links = dict(sub=str(links_cfg.get("sub", "")), sign=str(links_cfg.get("sign", "")), entries=None, links=entries,
                         toc_sub=str(links_cfg.get("toc_sub", "")) or None)
            if links["toc_sub"] is None:
                links.pop("toc_sub")

    date_long, date_mono = fmt_dates(cfg)
    title = args.title or cfg.get("title") or "Hotline"
    edition_key = str(cfg.get("edition", "weekday"))
    issue = dict(title=title, edition_key=edition_key, line=str(cfg.get("issue_label", "") or ""),
                 date_long=date_long, date_mono=date_mono, time=str(cfg.get("time", "") or ""),
                 signature=str(cfg.get("signature", "") or ""), labels=cfg.get("labels") or {},
                 sample=bool(cfg.get("sample", False)))
    for k in ("masthead", "edition_name", "subtitle"):
        pass
    if cfg.get("masthead"):
        issue["masthead"] = str(cfg["masthead"])
    if cfg.get("edition_name"):
        issue["edition"] = str(cfg["edition_name"])
    if "subtitle" in cfg and cfg["subtitle"] is not None:
        issue["edition_sub"] = str(cfg["subtitle"])
    lightbox = cfg.get("lightbox", True)
    if not isinstance(lightbox, bool):
        sys.exit("Config 'lightbox' must be true or false.")
    issue["lightbox"] = lightbox
    studio = str(cfg.get("studio") or "Hotline").strip() or "Hotline"
    model = str(cfg.get("model") or "Unknown").strip() or "Unknown"
    set_name = str(cfg.get("set") or photos.name).strip() or photos.name
    issue["photo_prefix"] = "/".join(part.replace("/", "-") for part in (studio, model, set_name))
    issue["callback"] = bool(cfg.get("callback", False))
    last_call = cfg.get("last_call", cfg.get("lastCall", edition_key == "annual"))
    if not isinstance(last_call, bool):
        sys.exit("Config 'last_call' must be true or false.")
    issue["last_call"] = last_call
    issue["blind_pick"] = ""
    cover_max_width = cfg.get("cover_max_width")
    if cover_max_width is not None and (isinstance(cover_max_width, bool) or not isinstance(cover_max_width, int) or cover_max_width < 1):
        sys.exit("Config 'cover_max_width' must be a positive whole number of pixels, or omitted to keep full resolution.")
    issue["cover_max_width"] = cover_max_width
    if edition_key not in EDITIONS:
        sys.exit(f"Unknown edition {edition_key!r}; choose one of {', '.join(EDITIONS)}")

    issue = resolve_branding(issue)
    for w in check_display_glyphs(issue, cover, final_blocks, links):
        print("WARNING:", w)

    pdf_name = str(cfg.get("pdf_name") or "issue.pdf")
    shown = [f"{issue['photo_prefix']}/01"]
    next_number = 2
    for block in final_blocks:
        for _photo in block["photos"]:
            shown.append(f"{issue['photo_prefix']}/{next_number:02d}")
            next_number += 1
    issue["shown_json"] = json.dumps(shown)
    blind_pick = str(cfg.get("blind_pick", cfg.get("blindPick", "")) or "").strip()
    if blind_pick:
        if not (issue["callback"] or issue["last_call"]):
            sys.exit("Config 'blind_pick' is only for a Callback or Last Call issue.")
        if blind_pick.isdigit():
            blind_pick = f"{issue['photo_prefix']}/{int(blind_pick):02d}"
        if blind_pick not in shown:
            sys.exit(f"Config 'blind_pick' photo {blind_pick!r} is not in this issue.")
    issue["blind_pick"] = blind_pick
    pdf, pages = build_issue(edition_key, issue, cover, final_blocks, previews, links, out,
                             toc_sub=str(cfg.get("toc_sub", "") or ""), toc_note=str(cfg.get("toc_note", "") or ""),
                             pdf=args.pdf, png=args.png, pdf_name=pdf_name)
    write_cover_jpeg(cover_path, out / f"{out.name}.cover.jpg")
    issue_date = cfg.get("date")
    if isinstance(issue_date, (datetime.date, datetime.datetime)):
        issue_date = issue_date.isoformat()[:10]
    elif issue_date:
        issue_date = str(issue_date)
    else:
        issue_date = datetime.date.today().isoformat()
    photo_count = 1 + sum(len(b["photos"]) for b in final_blocks)
    meta_args = dict(
        date=issue_date,
        title=f"{model} - {set_name}",
        magazine=str(issue.get("title") or title),
        studio=studio,
        model=model,
        set_name=set_name,
        callback=issue["callback"],
        last_call=issue["last_call"],
        photo_count=photo_count,
        blind_pick=issue["blind_pick"],
    )
    write_issue_meta(out / f"{out.name}.meta.json", **meta_args)
    if args.single_file:
        sys.path.insert(0, str(KIT_DIR / "tools"))
        from inline_single_file import inline
        inline(out / "index.html", out / "issue-single-file.html")
        write_cover_jpeg(cover_path, out / "issue-single-file.cover.jpg")
        write_issue_meta(out / "issue-single-file.meta.json", **meta_args)
    total = 1 + sum(len(b["photos"]) for b in final_blocks)
    print(f"Built {out / 'index.html'}  ({pages} pages, {total} photos, {len(final_blocks)} blocks)")
    if pdf:
        print(f"PDF: {pdf}")
    if args.single_file:
        print(f"Single file: {out / 'issue-single-file.html'}")
        print(f"Cover: {out / 'issue-single-file.cover.jpg'}")
        print(f"Meta: {out / 'issue-single-file.meta.json'}")


if __name__ == "__main__":
    main()
