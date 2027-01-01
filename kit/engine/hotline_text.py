"""Display text drawn as inline SVG outlines (Hiatus, Michroma) so no font files ship with the HTML or PDF.
Glyph data: engine/hotline-assets/glyphs.json (made by tools/build_glyphs.py).
Usage in Jinja:  {{ dsp("Call Log", "hiatus", wrap=14) }}  then size it with CSS font-size on the .dsp element
(the svg is width: calc(var(--ew) * 1em), so 1em = the font size; max-width:100% shrinks it on phones).
  wrap   = max line width in em (greedy-balanced line breaks); None = one line
  track  = letter spacing in em      lh = line height in em (multi-line)      align = left|center|right
"""
import json
import unicodedata
from functools import lru_cache
from pathlib import Path
from markupsafe import Markup, escape

# Close stand-ins for characters a display font may lack. Hiatus has no curly quotes, dashes, or accents.
_STANDINS = {
    "\u2013": "-",
    "\u2014": "-",
    "\u2018": "'",
    "\u2019": "'",
    "\u201c": '"',
    "\u201d": '"',
    "\u2026": "...",
    "\u2022": "*",
    "\u00b7": ".",
    "\u00a0": " ",
}

_G = None
def _data():
    global _G
    if _G is None:
        _G = json.loads((Path(__file__).resolve().parent / "hotline-assets" / "glyphs.json").read_text())
    return _G

def _glyph_name(font, char):
    """Glyph for one character, or a safe fallback. Never returns a name the font does not have."""
    f = _data()[font]
    cm = f["cmap"]
    glyphs = f["glyphs"]

    def usable(candidate):
        name = cm.get(candidate)
        return name if name in glyphs else None

    direct = usable(char)
    if direct:
        return direct
    standin = _STANDINS.get(char)
    if standin:
        names = [usable(part) for part in standin]
        if all(names):
            return names
    decomposed = unicodedata.normalize("NFKD", char)
    base = "".join(part for part in decomposed if not unicodedata.combining(part))
    if base and base != char:
        names = [usable(part) for part in base]
        if names and all(names):
            return names
    for fallback in ("?", " "):
        name = usable(fallback)
        if name:
            return name
    return None

def _shape(font, text):
    """-> list of glyph names. Missing characters fall back instead of crashing."""
    f = _data()[font]; ligs = {tuple(l[0]): l[1] for l in f["ligs"]}
    names = []
    for char in text:
        resolved = _glyph_name(font, char)
        if resolved is None:
            continue
        if isinstance(resolved, list):
            names.extend(resolved)
        else:
            names.append(resolved)
    out, i = [], 0
    maxl = max((len(k) for k in ligs), default=1)
    while i < len(names):
        for n in range(maxl, 1, -1):
            if tuple(names[i:i + n]) in ligs: out.append(ligs[tuple(names[i:i + n])]); i += n; break
        else:
            out.append(names[i]); i += 1
    return out

def _layout_line(font, text, track):
    f = _data()[font]; up = f["upm"]; G = f["glyphs"]; K = f["kern"]
    names = _shape(font, text); x = 0.0; pl = []
    for i, n in enumerate(names):
        if n not in G:
            continue
        pl.append((n, x)); adv = G[n]["adv"]
        if i + 1 < len(names): adv += K.get(n, {}).get(names[i + 1], 0)
        x += adv + track * up
    return pl, x - (track * up if names else 0)

def _width_em(font, text, track):
    return _layout_line(font, text, track)[1] / _data()[font]["upm"]

def _break(font, text, wrap, track):
    words = text.split(); lines, cur = [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if cur and _width_em(font, t, track) > wrap: lines.append(cur); cur = w
        else: cur = t
    if cur: lines.append(cur)
    return lines

def _balanced(font, text, wrap, track):
    base = _break(font, text, wrap, track)
    if len(base) < 2: return base
    lo, hi = max(_width_em(font, w, track) for w in text.split()), wrap
    for _ in range(18):
        mid = (lo + hi) / 2
        if len(_break(font, text, mid, track)) <= len(base): hi = mid
        else: lo = mid
    return _break(font, text, hi, track)

def dsp(text, font="hiatus", wrap=None, track=0.0, lh=1.0, align="center", cls="", upper=False):
    text = str(text)
    if upper: text = text.upper()
    D = _data()[font]; up = D["upm"]; G = D["glyphs"]; k = 1000.0 / up   # viewBox in 1/1000 em
    lines = _balanced(font, text, wrap, track) if wrap else [text]
    laid = [_layout_line(font, ln, track) for ln in lines]
    wmax = max((w for _, w in laid), default=0)
    paths, x0, x1, y0, y1 = [], 1e9, -1e9, 1e9, -1e9
    step = lh * 1000.0
    for li, (pl, w) in enumerate(laid):
        off = {"left": 0, "center": (wmax - w) / 2, "right": wmax - w}[align]
        dy = li * step
        for n, x in pl:
            g = G[n]
            if not g["d"]: continue
            tx, ty = (x + off) * k, dy
            paths.append(f'<path transform="translate({tx:.1f} {ty:.1f}) scale({k:.5f})" d="{g["d"]}"/>')
            bb = g["bb"]
            if bb:
                x0 = min(x0, tx + bb[0] * k); x1 = max(x1, tx + bb[2] * k)
                y0 = min(y0, ty - bb[3] * k); y1 = max(y1, ty - bb[1] * k)   # bb is y-up; we drew y-down
    pad = 12
    x0 -= pad; x1 += pad; y0 -= pad; y1 += pad
    ew, eh = (x1 - x0) / 1000.0, (y1 - y0) / 1000.0
    # baseline offset (em) of first line from the svg top, handy for CSS alignment
    label = escape(text)
    svg = (f'<svg class="dsp {cls}" xmlns="http://www.w3.org/2000/svg" viewBox="{x0:.1f} {y0:.1f} {x1 - x0:.1f} {y1 - y0:.1f}" '
           f'style="--ew:{ew:.4f};--eh:{eh:.4f}" role="img" aria-label="{label}" fill="currentColor"><g>{"".join(paths)}</g></svg>')
    return Markup(svg)

if __name__ == "__main__":
    import sys
    print(dsp(" ".join(sys.argv[1:]) or "Hotline"))


def missing_glyphs(text, font="hiatus"):
    """Characters of text that the display font has no glyph for. They fall back to a stand-in or '?'."""
    cm = _data()[font]["cmap"]
    return sorted({c for c in str(text) if c not in cm and not c.isspace()})


def available_characters(font="hiatus"):
    return "".join(sorted(_data()[font]["cmap"]))
