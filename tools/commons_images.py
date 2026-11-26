#!/usr/bin/env python3
"""Nala: fetch freely licensed images from Wikimedia Commons (Wikipedia's free photo library) for our sail models.

Polite by Wikimedia's API rules: descriptive User-Agent with contact (the project's public GitHub page), one request at
a time, about one per second. Keeps only files whose licence is public domain or a Creative Commons licence that
allows reuse (CC0, CC BY, CC BY-SA). Every image is a SISTER-SHIP image: it shows the model, not necessarily one of
our boats. Writes files under bronze_local/images/<model>/ and a manifest.jsonl with licence, author and credit.

Usage (from ~/nala-project):  python3 -I tools/commons_images.py "<search>" "<model label>" [more pairs...]
"""
import hashlib, json, os, re, sys, time, urllib.parse, urllib.request

UA = "NalaPedigreeBot/0.1 (https://github.com/the-nala-project; sailing-yacht pedigree research) python-urllib"
API = "https://commons.wikimedia.org/w/api.php"
FREE = re.compile(r"^(public domain|pd|cc0|cc[- ]by(-sa)?( \d\.\d)?|cc[- ]by(-sa)? \d\.\d [a-z]+)", re.I)
OUT = "bronze_local/images"

def get(params):
    url = API + "?" + urllib.parse.urlencode({**params, "format": "json"})
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    time.sleep(1.0)
    return json.load(urllib.request.urlopen(req, timeout=60))

def plain(html):
    return re.sub(r"<[^>]+>", "", html or "").strip()

def kind_of(title):
    t = title.lower()
    if "brochure" in t: return "brochure"
    if "sail plan" in t or "sailplan" in t: return "sail_plan"
    if "lines" in t or "drawing" in t or "profile" in t: return "line_drawing"
    if any(w in t for w in ("interior", "cabin", "saloon", "galley")): return "interior"
    return "photo"

def main(pairs):
    os.makedirs(OUT, exist_ok=True)
    manifest = open(os.path.join(OUT, "manifest.jsonl"), "a")
    for search, model in pairs:
        found = get({"action": "query", "list": "search", "srnamespace": 6, "srlimit": 20, "srsearch": search})
        titles = [x["title"] for x in found.get("query", {}).get("search", [])]
        if not titles:
            print(f"0 files   {model}  ({search})"); continue
        info = get({"action": "query", "prop": "imageinfo", "titles": "|".join(titles), "iiprop": "url|size|mime|sha1|extmetadata",
                    "iiurlwidth": 1600})
        kept = 0
        for p in info.get("query", {}).get("pages", {}).values():
            ii = (p.get("imageinfo") or [{}])[0]
            md = ii.get("extmetadata", {})
            lic = plain(md.get("LicenseShortName", {}).get("value", ""))
            if not FREE.match(lic) or not ii.get("mime", "").startswith("image/"):
                print(f"   skip ({lic or 'no licence'}): {p['title']}"); continue
            src = ii.get("thumburl") or ii["url"]
            raw = urllib.request.urlopen(urllib.request.Request(src, headers={"User-Agent": UA}), timeout=120).read()
            time.sleep(1.0)
            ext = os.path.splitext(urllib.parse.urlparse(src).path)[1] or ".jpg"
            folder = os.path.join(OUT, re.sub(r"[^a-z0-9]+", "-", model.replace(":", "-").lower()).strip("-"))
            os.makedirs(folder, exist_ok=True)
            sha = hashlib.sha256(raw).hexdigest()
            path = os.path.join(folder, sha[:16] + ext)
            open(path, "wb").write(raw)
            # "designer:<name>" = an example of that naval architect's work, not a sister ship of our models
            is_designer = model.startswith("designer:")
            rec = {"model": model.split(":", 1)[-1], "depicts": "designer_work" if is_designer else "sistership", "kind": kind_of(p["title"]), "source": "Wikimedia Commons",
                   "title": p["title"], "page_url": ii.get("descriptionurl"), "file_url": src, "local_path": path,
                   "sha256": sha, "mime": ii.get("mime"), "width": ii.get("thumbwidth") or ii.get("width"),
                   "height": ii.get("thumbheight") or ii.get("height"), "license": lic,
                   "license_url": plain(md.get("LicenseUrl", {}).get("value", "")),
                   "author": plain(md.get("Artist", {}).get("value", "")),
                   "credit": plain(md.get("Credit", {}).get("value", "")), "bytes": len(raw)}
            manifest.write(json.dumps(rec) + "\n"); kept += 1
            print(f"   kept  {rec['kind']:<9} {lic:<14} {p['title'][:60]}")
        print(f"{kept} kept   {model}  ({search})")

if __name__ == "__main__":
    a = sys.argv[1:]
    main(list(zip(a[0::2], a[1::2])))
