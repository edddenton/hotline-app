#!/usr/bin/env python3
"""Pack a built issue folder into ONE self-contained HTML file (images, fonts and CSS assets embedded as base64).

    python tools/inline_single_file.py OUT/index.html [OUT/issue-single-file.html]

The result opens in any browser straight from disk, with no other files next to it.
It is bigger than the folder (base64 adds about a third), so for large issues consider resizing photos first.
"""
import base64, mimetypes, re, sys
from pathlib import Path
from urllib.parse import unquote

mimetypes.add_type("font/ttf", ".ttf")
mimetypes.add_type("font/otf", ".otf")


def _data_uri(path):
    mime = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
    return f"data:{mime};base64," + base64.b64encode(path.read_bytes()).decode("ascii")


def _is_local(ref):
    return ref and not re.match(r"^(data:|https?:|//|#|mailto:)", ref)


def inline(index_html, dest=None):
    index_html = Path(index_html).resolve()
    base = index_html.parent
    dest = Path(dest) if dest else base / "issue-single-file.html"
    html = index_html.read_text(encoding="utf-8")
    missing = []

    def embed(ref):
        p = (base / unquote(ref.split("#")[0].split("?")[0])).resolve()
        if not p.is_file():
            missing.append(ref)
            return None
        return _data_uri(p)

    def css_url(m):
        ref = m.group(2).strip()
        if not _is_local(ref):
            return m.group(0)
        uri = embed(ref)
        return m.group(0) if uri is None else f'url("{uri}")'

    def attr(m):
        ref = m.group(3)
        if not _is_local(ref):
            return m.group(0)
        uri = embed(ref)
        return m.group(0) if uri is None else f'{m.group(1)}={m.group(2)}{uri}{m.group(2)}'

    # Leave inline scripts untouched; the lightbox reads the embedded src of each photo at runtime.
    parts = re.split(r"(<script\b[^>]*>.*?<\/script>)", html, flags=re.S | re.I)
    for i, part in enumerate(parts):
        if i % 2 == 1:
            continue
        part = re.sub(r"url\(\s*(['\"]?)([^)'\"]+)\1\s*\)", css_url, part)
        parts[i] = re.sub(r"\b(src|href)=(['\"])([^'\"]+)\2", attr, part)
    html = "".join(parts)
    dest.write_text(html, encoding="utf-8")
    if missing:
        print("WARNING: could not embed:", ", ".join(sorted(set(missing))))
    return dest


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = inline(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
    print(f"Wrote {out} ({out.stat().st_size / 1e6:.1f} MB)")
