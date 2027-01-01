#!/usr/bin/env python3
"""pick.py LOOKDIR N CHUNKDIR SLUG "CLASS LABEL" AUTHOR SOURCE PAGE_URL CAPTION
Copies photo N as CHUNKDIR/SLUG/SLUG_header.jpg (portrait cropped to 4:3), writes credits.csv, adds SLUG|LABEL to CHUNKDIR/manifest.txt"""
import sys, os, csv
from PIL import Image
look, n, chunk, slug, label, author, source, page, cap = sys.argv[1:10]
d = f"{chunk}/{slug}"; os.makedirs(d, exist_ok=True)
im = Image.open(f"{look}/{int(n):02d}.jpg")
if im.height > im.width * 0.8:   # portrait or square: centre crop to 4:3
    h = int(im.width * 0.75); top = max(0, (im.height - h) // 2); im = im.crop((0, top, im.width, top + h))
if im.width > 2000: im = im.resize((2000, int(im.height * 2000 / im.width)))
f = f"{slug}_header.jpg"; im.save(f"{d}/{f}", quality=90)
with open(f"{d}/credits.csv", "w", newline="") as o:
    w = csv.writer(o); w.writerow(["file", "license", "author", "source", "page_url", "caption"]); w.writerow([f, "Credit pending", author, source, page, cap])
m = f"{chunk}/manifest.txt"; lines = [l for l in (open(m).read().splitlines() if os.path.exists(m) else []) if not l.startswith(slug + "|")]
open(m, "w").write("\n".join(lines + [f"{slug}|{label}"]) + "\n"); print(d, im.size)
