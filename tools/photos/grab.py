#!/usr/bin/env python3
"""grab.py URL OUTDIR [N]: listing photos from a broker page, in page order, big ones only; writes OUTDIR/sheet.jpg (numbered) and OUTDIR/src.txt"""
import sys, re, os, io, urllib.request, html
from PIL import Image, ImageDraw
UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36"
def get(u):
    r = urllib.request.Request(u, headers={"User-Agent": UA, "Accept": "text/html,application/xhtml+xml,image/avif,image/webp,*/*", "Accept-Language": "en-US,en;q=0.9"})
    return urllib.request.urlopen(r, timeout=40).read()
url, out = sys.argv[1], sys.argv[2]; n = int(sys.argv[3]) if len(sys.argv) > 3 else 8
os.makedirs(out, exist_ok=True)
page = html.unescape(get(url).decode("utf-8", "replace")).replace("\\/", "/")
cands = re.findall(r'https?://[^"\'\s<>()]+?\.(?:jpe?g|webp|png)(?:\?[^"\'\s<>()]*)?', page, re.I)
seen, keep = set(), []
for c in cands:
    if re.search(r'logo|icon|avatar|sprite|badge|flag|/w1[0-9]{2}/|/w[0-9]{2}/|thumb|_sm\.|favicon|article/|event/|staff|broker', c, re.I): continue
    k = re.sub(r'\?.*', '', c)
    if k in seen: continue
    seen.add(k); keep.append(c)
imgs = []
for c in keep:
    if len(imgs) >= n: break
    try:
        im = Image.open(io.BytesIO(get(c))); im.load()
        if im.width < 700: continue
        im = im.convert("RGB"); p = f"{out}/{len(imgs)+1:02d}.jpg"; im.save(p, quality=92); imgs.append((p, c, im.size))
    except Exception as e: pass
open(f"{out}/src.txt", "w").write(url + "\n" + "\n".join(f"{os.path.basename(p)} {w}x{h} {c}" for p, c, (w, h) in imgs) + "\n")
if imgs:
    W = 360; rows = (len(imgs) + 3) // 4; sheet = Image.new("RGB", (4 * W, rows * 250), "white"); d = ImageDraw.Draw(sheet)
    for i, (p, c, _) in enumerate(imgs):
        im = Image.open(p); im.thumbnail((W - 6, 240)); x, y = (i % 4) * W, (i // 4) * 250; sheet.paste(im, (x + 3, y + 3)); d.rectangle([x + 3, y + 3, x + 40, y + 30], fill="yellow"); d.text((x + 10, y + 8), str(i + 1), fill="black")
    sheet.save(f"{out}/sheet.jpg", quality=80)
print(len(imgs), "photos")
