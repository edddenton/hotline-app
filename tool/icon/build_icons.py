#!/usr/bin/env python3
"""Build the Hotline app icon, option C: stacked Hot/line.

Artwork comes from kit/engine/hotline-template.html macros and the Hiatus
outlines in kit/engine/hotline-assets/glyphs.json.
"""
import json, re, math, io, shutil
from pathlib import Path
from playwright.sync_api import sync_playwright
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
KIT = ROOT / "kit"
OUT = Path(__file__).resolve().parent / "out"
T = (KIT / "engine/hotline-template.html").read_text()
F = json.loads((KIT / "engine/hotline-assets/glyphs.json").read_text())["hiatus"]
N = 1024
SAFE_R = N * 66 / 108 / 2   # Android's guaranteed safe circle: 66 dp of 108 dp

def macro(name):
    return re.search(r"\{%- macro " + name + r"\([^)]*\) -%\}(.*?)\{%- endmacro -%\}", T, re.S).group(1)

def split_svg(s):
    s = s.replace("{{ id }}", "")
    inner = re.sub(r"^\s*<svg[^>]*>|</svg>\s*$", "", s.strip())
    defs = "".join(re.findall(r"<defs>(.*?)</defs>", inner, re.S))
    body = re.sub(r"<defs>.*?</defs>", "", inner, flags=re.S)
    body = re.sub(r"\{%.*?%\}", "", body, flags=re.S)
    return defs, body

SUN_DEFS, SUN = split_svg(macro("sun"))
_, TRI = split_svg(macro("tri"))

def word_data(text):
    G = F["glyphs"]; x = 0; paths = []
    x0=y0=1e9; x1=y1=-1e9
    for c in text:
        n = F["cmap"][c]; g = G[n]
        paths.append(f'<path transform="translate({x:.1f} 0)" d="{g["d"]}"/>')
        b = g["bb"]
        x0=min(x0,x+b[0]); x1=max(x1,x+b[2])
        y0=min(y0,-b[3]); y1=max(y1,-b[1])
        x += g["adv"] + F["kern"].get(n,{}).get("",0)
    return "".join(paths), (x0,y0,x1,y1)

def word(text, width=None, height=None, cx=512, cy=512, color="#FFFFFF", scale=None):
    p,(x0,y0,x1,y1)=word_data(text)
    s = scale or (width/(x1-x0) if width else height/(y1-y0))
    return (f'<g aria-label="{text}" fill="{color}" transform="translate({cx-(x0+x1)/2*s:.2f} {cy-(y0+y1)/2*s:.2f}) scale({s:.5f})">{p}</g>')

def sun(diameter, cx=512, cy=512, opacity=1):
    s=diameter/156
    return f'<g opacity="{opacity}" transform="translate({cx-100*s:.2f} {cy-100*s:.2f}) scale({s:.5f})"><circle cx="100" cy="100" r="78" fill="url(#sf)" mask="url(#sm)"/></g>'

def tri(scale, cx=512, cy=512, width_px=10, opacity=1):
    t = TRI
    def repl(m):
        factor=float(m.group(1))/1.5
        return f'stroke-width="{width_px*factor/scale:.3f}"'
    t=re.sub(r'stroke-width="([\d.]+)"', repl, t)
    t=t.replace("<polygon ", '<polygon stroke-linejoin="round" ')
    return f'<g fill="none" opacity="{opacity}" transform="translate({cx-180*scale:.2f} {cy-160*scale:.2f}) scale({scale:.5f})">{t}</g>'

def shade(cx,cy,rx,ry,opacity):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="#06050A" opacity="{opacity}" filter="url(#soft)"/>'

def glow(cx=512,cy=512,r=250,color="#FF4EB0",op=.45):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#bgglow)" opacity="{op/.55:.3f}"/>'

DEFS = f"""<defs>
{SUN_DEFS}
<radialGradient id="bgglow"><stop offset="0" stop-color="#FF4EB0" stop-opacity=".55"/><stop offset="1" stop-color="#FF4EB0" stop-opacity="0"/></radialGradient>
<radialGradient id="pinkbg" cx="50%" cy="35%" r="75%"><stop offset="0" stop-color="#701E96"/><stop offset=".55" stop-color="#3A1F5C"/><stop offset="1" stop-color="#1B0F2C"/></radialGradient>
<filter id="soft" x="-50%" y="-100%" width="200%" height="300%"><feGaussianBlur stdDeviation="28"/></filter>
</defs>"""

stack_scale=560/ (word_data("line")[1][2]-word_data("line")[1][0])

OPTION = dict(
   slug="C-stacked",
   title="Stacked wordmark",
   desc="“Hot” over “line” on a brighter purple background.",
   bg='<rect width="1024" height="1024" fill="url(#pinkbg)"/>'+glow(512,512,370,op=.30),
   fg=tri(2.45,512,520,12)+sun(565,512,512,.62)+shade(512,515,250,230,.25)
      +word("Hot",scale=stack_scale*.94,cx=535,cy=365)
      +word("line",scale=stack_scale*.94,cx=490,cy=665)
)

def svg(content, title="Hotline", view="0 0 1024 1024"):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="{view}" role="img" aria-label="{title}"><title>{title}</title>{DEFS}{content}</svg>\n'

def screenshot(page, content, n=1024, transparent=True):
    page.set_viewport_size({"width":n,"height":n})
    page.set_content(f'<html><head><style>html,body{{margin:0;padding:0;background:transparent;overflow:hidden}}svg{{display:block;width:{n}px;height:{n}px}}</style></head><body>{content}</body></html>')
    data=page.screenshot(omit_background=transparent, clip={"x":0,"y":0,"width":n,"height":n})
    return data

def points(img, threshold=128):
    a=img.convert("RGBA").getchannel("A")
    px=a.load()
    return [(x,y) for y in range(0,N,2) for x in range(0,N,2) if px[x,y]>=threshold]

def chrome_path():
    for candidate in ("/usr/bin/google-chrome", "/usr/local/bin/google-chrome", "/usr/bin/google-chrome-stable"):
        if Path(candidate).exists():
            return candidate
    found = shutil.which("google-chrome") or shutil.which("chromium")
    if not found:
        raise SystemExit("Chrome or Chromium is required to render the icon.")
    return found

def main():
    (OUT/"layers").mkdir(parents=True, exist_ok=True)
    (OUT/"visible").mkdir(parents=True, exist_ok=True)
    o = OPTION
    with sync_playwright() as pw:
        browser=pw.chromium.launch(executable_path=chrome_path(), args=["--no-sandbox"])
        page=browser.new_page(device_scale_factor=1)
        im=Image.open(io.BytesIO(screenshot(page,svg(o["fg"]))))
        pts=points(im)
        xs=[p[0] for p in pts]; ys=[p[1] for p in pts]
        cx=(min(xs)+max(xs))/2; cy=(min(ys)+max(ys))/2
        best=None
        for dx in range(-60,61,10):
          for dy in range(-60,61,10):
            xx,yy=cx+dx,cy+dy
            rr=0
            for x,y in pts[::3]:
                d=(x-xx)**2+(y-yy)**2
                if d>rr:
                    rr=d
                    if best and rr>best[0]: break
            if best is None or rr<best[0]:
                best=(rr,xx,yy)
        _,cx,cy=best
        radius=max(math.hypot(x-cx,y-cy) for x,y in pts)
        scale=(SAFE_R-5)/radius
        tr=f'<g id="foreground" transform="translate({512-cx*scale:.3f} {512-cy*scale:.3f}) scale({scale:.5f})">{o["fg"]}</g>'
        slug=o["slug"]
        master=svg(o["bg"]+tr, f"Hotline icon C: {o['title']}")
        front=svg(tr,"Hotline icon C foreground")
        back=svg(o["bg"],"Hotline icon C background")
        inset=N*18/108
        visible=svg(o["bg"]+tr,f"Hotline icon C: {o['title']}",view=f"{inset:.4f} {inset:.4f} {N-2*inset:.4f} {N-2*inset:.4f}")
        files=[
          (OUT/f"{slug}.svg",master),
          (OUT/"layers"/f"{slug}-foreground.svg",front),
          (OUT/"layers"/f"{slug}-background.svg",back),
          (OUT/"visible"/f"{slug}.svg",visible),
        ]
        for path,content in files:
            path.write_text(content)
            path.with_suffix(".png").write_bytes(screenshot(page,content))
        fp=points(Image.open(OUT/"layers"/f"{slug}-foreground.png"),32)
        maxr=max(math.hypot(x-511.5,y-511.5) for x,y in fp)
        report={"C": dict(max_foreground_radius_percent=round(maxr/N*100,2),
                         diameter_percent=round(maxr/N*200,2),scale=round(scale,3))}
        print("C", report["C"], flush=True)
        browser.close()
    (OUT/"safe-zone-check.json").write_text(json.dumps(report,indent=2)+"\n")
    if report["C"]["diameter_percent"] > 66:
        raise SystemExit("Foreground exceeds the 66/108 Android safe zone.")

if __name__=="__main__":
    main()
