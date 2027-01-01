#!/usr/bin/env python3
"""Export Hiatus + Michroma glyph outlines, advances, kerning and ligatures to hotline-assets/glyphs.json
so hotline_text.py can draw display text as SVG paths (no font files needed at build time or when hosted).
Needs fontTools (pip install fonttools). Michroma lives in fonts/michroma/. Hiatus is not in the repository: put Hiatus.ttf in fonts-local/ before regenerating.
Paths are relative to the kit folder, so this works wherever the kit is unpacked.
Usage: python tools/build_glyphs.py"""
import json
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

T = Path(__file__).resolve().parent.parent
FONTS = {"hiatus": T / "fonts-local/Hiatus.ttf", "michroma": T / "fonts/michroma/Michroma-Regular.ttf"}
CHARS = [chr(c) for c in range(32, 127)] + [chr(c) for c in range(160, 256)] + list("\u2018\u2019\u201c\u201d\u2013\u2014\u2026\u2022\u00b7")

def kern_pairs(font, names):
    out = {}
    gpos = font["GPOS"].table if "GPOS" in font else None
    if not gpos: return out
    idx = set()
    for fr in gpos.FeatureList.FeatureRecord:
        if fr.FeatureTag == "kern": idx.update(fr.Feature.LookupListIndex)
    for li in sorted(idx):
        for st in gpos.LookupList.Lookup[li].SubTable:
            if st.LookupType == 9: st = st.ExtSubTable
            if st.LookupType != 2: continue
            cov = st.Coverage.glyphs
            if st.Format == 1:
                for g, ps in zip(cov, st.PairSet):
                    if g not in names: continue
                    for pv in ps.PairValueRecord:
                        v = getattr(pv.Value1, "XAdvance", 0) if pv.Value1 else 0
                        if v and pv.SecondGlyph in names: out.setdefault(g, {}).setdefault(pv.SecondGlyph, v)
            else:
                c1 = st.ClassDef1.classDefs; c2 = st.ClassDef2.classDefs
                for g in cov:
                    if g not in names: continue
                    rec = st.Class1Record[c1.get(g, 0)]
                    for h in names:
                        v = rec.Class2Record[c2.get(h, 0)].Value1
                        v = getattr(v, "XAdvance", 0) if v else 0
                        if v: out.setdefault(g, {}).setdefault(h, v)
    return out

def ligatures(font):
    out = []
    if "GSUB" not in font: return out
    gsub = font["GSUB"].table
    idx = set()
    for fr in gsub.FeatureList.FeatureRecord:
        if fr.FeatureTag == "liga": idx.update(fr.Feature.LookupListIndex)
    for li in sorted(idx):
        for st in gsub.LookupList.Lookup[li].SubTable:
            if st.LookupType == 7: st = st.ExtSubTable
            if st.LookupType != 4: continue
            for first, ligs in st.ligatures.items():
                for l in ligs: out.append([[first] + list(l.Component), l.LigGlyph])
    return out

data = {}
for key, path in FONTS.items():
    if not path.is_file():
        raise SystemExit(f"Missing {path}. See FONTS.md for where to place the font before regenerating glyphs.")
    f = TTFont(path); gs = f.getGlyphSet(); cmap = f.getBestCmap(); upm = f["head"].unitsPerEm
    cm = {c: cmap[ord(c)] for c in CHARS if ord(c) in cmap}
    ligs = ligatures(f)
    need = set(cm.values()) | {l[1] for l in ligs}
    glyphs = {}
    for n in sorted(need):
        sp = SVGPathPen(gs, ntos=lambda v: f"{round(v)}")
        gs[n].draw(TransformPen(sp, (1, 0, 0, -1, 0, 0)))  # y-down
        bp = BoundsPen(gs); gs[n].draw(bp); b = bp.bounds
        glyphs[n] = dict(adv=f["hmtx"][n][0], d=sp.getCommands(), bb=[round(v) for v in b] if b else None)
    kp = kern_pairs(f, need)
    os2 = f["OS/2"]
    data[key] = dict(upm=upm, cap=getattr(os2, "sCapHeight", 0), asc=f["hhea"].ascent, desc=f["hhea"].descent,
                     cmap=cm, glyphs=glyphs, kern=kp, ligs=[l for l in ligs if all(g in need for g in l[0])])
    print(key, len(glyphs), "glyphs", sum(len(v) for v in kp.values()), "kern pairs", len(ligs), "ligs")
out = T / "engine/hotline-assets/glyphs.json"
out.write_text(json.dumps(data, separators=(",", ":")))
print(out, out.stat().st_size)
