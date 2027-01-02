#!/usr/bin/env python3
"""Public pages, whole: every line of text, picture and link (BJ Dec 3 2026: nothing drops off a public page unseen).
  page_snap.py snap BASE_URL OUT.json [paths.json]   read the pages (main pages, every class page and public dossier link they carry)
  page_snap.py diff BEFORE.json AFTER.json           print what BEFORE has and AFTER does not; exit 1 if anything
  page_snap.py main OUT.json [/page ...]             write the short list: the main pages (no sitemap), the Paine class and the named pages
  page_snap.py watch BASE_URL LOG SECONDS            ask for / and /healthz every 5 s; log every answer that is not 200
Only reads. Exit 2 = could not do the job (never counts as "nothing lost")."""
import collections, concurrent.futures, json, os, re, sys, time, urllib.error, urllib.request
from html.parser import HTMLParser
MAIN = "/ /sail /sail/motor-sailors /power /power/trawlers /designers /builders /fleet /finder /about /services /voyages /pricing /guide/rigs /sitemap.xml".split()
INLINE = set("a abbr b bdi br cite code em font i img input label mark s small span strong sub sup u wbr time".split())
PAINE = ("/designers", "Chuck Paine")   # checked by name, every time

def get(url, tries=3):
    for n in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "nala-page-check script curl"}), timeout=60) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            if e.code < 500: return e.code, b""
            err = e
        except Exception as e: err = e
        time.sleep(3 * (n + 1))
    if isinstance(err, urllib.error.HTTPError): return err.code, b""
    print(f"could not read {url}: {err}", file=sys.stderr); sys.exit(2)

class Page(HTMLParser):
    def __init__(s, base): super().__init__(); s.base, s.items, s.text, s.skip = base, collections.Counter(), "", 0
    def flush(s):
        t = " ".join(s.text.split()); s.text = ""
        if t: s.items["text  " + t] += 1
    def clean(s, u): return re.sub(r"[?&]r=\d+", "", u.replace(s.base, ""))
    def handle_starttag(s, tag, a):
        a = dict(a)
        if tag in ("script", "style"): s.skip += 1
        if tag not in INLINE: s.flush()
        if tag == "img": s.items[f"image {s.clean(a.get('src') or '')} | {a.get('alt') or ''}"] += 1
        if tag in ("a", "area") and a.get("href"): s.items["link  " + s.clean(a["href"])] += 1
        if tag in ("iframe", "video", "source", "embed") and a.get("src"): s.items["video " + s.clean(a["src"])] += 1
    def handle_endtag(s, tag):
        if tag in ("script", "style") and s.skip: s.skip -= 1
        if tag not in INLINE: s.flush()
    def handle_data(s, d):
        if not s.skip: s.text += d.replace(s.base, "")

def read(base, path):
    c, body = get(base + path)
    if c != 200: return c, {}
    body = body.decode("utf-8", "replace")
    if path.endswith(".xml"): return c, dict(collections.Counter("link  " + re.sub(r"https?://[^/]+", "", u) for u in re.findall(r"<loc>([^<]+)", body)))
    p = Page(base); p.feed(body); p.close(); p.flush()
    return c, dict(p.items)

def snap(base, out, paths=None):
    pages, todo, seen = {}, list(paths or MAIN), set()
    with concurrent.futures.ThreadPoolExecutor(1) as pool:   # one at a time: three at once took as long on live (10 minutes) and load it
        while todo:
            batch = [p for p in dict.fromkeys(todo) if p not in seen]; seen.update(batch); todo = []
            for path, (c, items) in zip(batch, pool.map(lambda p: read(base, p), batch)):
                pages[path] = [c, items]
                if not paths:
                    for i in items:
                        if re.match(r"link  /(class|market|guide|services|legal|fleet)/[^?#/]+$", i): todo.append(i[6:])
    if not paths and len([p for p in pages if p.startswith("/class/")]) < 50: print("fewer than 50 class pages found", file=sys.stderr); sys.exit(2)
    # every picture on those pages must really load
    for src in sorted({i[6:].split(" | ")[0] for _, it in pages.values() for i in it if i.startswith("image /")}):
        pages["picture " + src] = [get(base + src)[0], {}]
    json.dump(pages, open(out, "w"))
    print(f"{base}: {len([p for p in pages if p[0] == '/'])} pages, {len([p for p in pages if p.startswith('picture')])} pictures read")

def paine(pages):
    items = pages.get(PAINE[0], [0, {}])[1]
    return any(i.startswith("image /img/") and i.endswith("| " + PAINE[1]) for i in items) and "text  " + PAINE[1] in items \
        and "link  /class/morris-frances" in items and pages.get("/class/morris-frances", [0])[0] == 200

NUM = re.compile(r"\d+")
def grew(old, new):
    """Lines of `old` missing from `new` that are in `new` with the same words and every number the same or larger.
    A number that went down, or any change of words, still counts as dropped."""
    gone = [i for i in old if new.get(i, 0) == 0]
    if not gone: return set()
    shapes = {}
    for j in new:
        shapes.setdefault(NUM.sub("#", j), []).append([int(x) for x in NUM.findall(j)])
    out = set()
    for i in gone:
        a = [int(x) for x in NUM.findall(i)]
        if a and any(len(b) == len(a) and all(y >= x for x, y in zip(a, b)) and b != a for b in shapes.get(NUM.sub("#", i), [])): out.add(i)
    return out

def words(t):
    """A text line as its words, split where inline pieces ran together ("RasmussenBaltic" -> Rasmussen, Baltic)."""
    return re.findall(r"[A-Z]?[a-z]+|[A-Z]+(?![a-z])|\d+|[^\sA-Za-z\d]", re.sub(r"^text  ", "", t))

def only_added(items, new):
    """BJ Jan 1 2027: a line that kept every word it had, in order, and only gained some (a new card in a list, a new jump link) has
    not dropped. Each changed new line can stand for one old line; lines of fewer than 4 words are never excused."""
    fresh = [i for i in new if i.startswith("text  ") and i not in items]
    out, used = set(), set()
    for i in items:
        if not i.startswith("text  ") or new.get(i, 0) > 0: continue
        w = words(i)
        if len(w) < 4: continue
        for j in fresh:
            if j in used: continue
            it = iter(words(j))
            if all(x in it for x in w): out.add(i); used.add(j); break
    return out

# BJ Jan 2 2027 ("altering a listing isn't deleting it"): these lines mark a blank. Fewer of them, or none, means a blank was
# filled in, never that something dropped off the page.
GAPS = {"no record on file", "not on file yet", "not on file"}
def is_gap(i): return i.startswith("text  ") and i[6:].strip().lower() in GAPS
# BJ Jan 2 2027 ("put the 10 criteria on everything"): the completeness meter counting fewer sections is a recount, not a drop, as
# long as the filled sections did not go down. "9 of 12 sections" -> "9 of 10 sections" passes; "9 of 12" -> "8 of 10" still stops.
METER = re.compile(r"\d+ of \d+ sections")
def recounted(old, new):
    shape = lambda t: re.sub(r"\d+", "#", METER.sub("@", t))
    filled = lambda t: int(METER.search(t).group(0).split()[0])
    out = set()
    for i in old:
        if new.get(i, 0) or not METER.search(i): continue
        if any(METER.search(j) and shape(j) == shape(i) and filled(j) >= filled(i) for j in new): out.add(i)
    return out

def diff(a, b):
    A, B = json.load(open(a)), json.load(open(b)); bad = []
    if not paine(A) : print("the BEFORE pages have no Chuck Paine section: that is already wrong", file=sys.stderr); sys.exit(2)
    if not paine(B): bad.append("/designers THE CHUCK PAINE SECTION IS NOT WHOLE")
    for p, (c, items) in A.items():
        if c != 200: continue
        c2, new = B.get(p, [0, {}])
        if c2 != 200: bad.append(f"{p} page-gone-{c2}"); continue
        if p == "/voyages":   # each boat's count of positions moves through the day: no boat's line may go, and no fewer numbers, but a number may change
            cells = lambda d: sum(n for i, n in d.items() if re.fullmatch(r"text  \d+", i))
            if cells(new) < cells(items): bad.append(f"{p} numbers in the list (were {cells(items)}, now {cells(new)})")
            items = {i: n for i, n in items.items() if not re.fullmatch(r"text  \d+", i)}
        grown = grew(items, new)   # BJ Dec 28 2026: a line whose numbers only went up ("1083 boats" -> "1084 boats") has not dropped
        grown |= only_added(items, new)
        grown |= recounted(items, new)   # BJ Jan 2 2027: a meter counting fewer sections, with no fewer filled
        for i, n in items.items():
            if is_gap(i): continue
            if new.get(i, 0) == 0 and i in grown: continue
            if new.get(i, 0) == 0: bad.append(f"{p} {i}")
            elif new[i] < n and not i.startswith("link"): bad.append(f"{p} {i} (was {n} times, now {new[i]})")
    print("\n".join(bad)); sys.exit(1 if bad else 0)

def watch(base, log, secs):
    end = time.time() + float(secs); n = bad = 0
    while time.time() < end:
        for p in ("/", "/healthz"):
            t = time.time(); n += 1
            try:
                with urllib.request.urlopen(urllib.request.Request(base + p, headers={"User-Agent": "nala-page-check script curl"}), timeout=15) as r: c = str(r.status); r.read()
            except urllib.error.HTTPError as e: c = str(e.code)
            except Exception as e: c = repr(e)
            took = time.time() - t
            if c != "200" or took > 10:
                bad += 1; open(log, "a").write(f"{time.strftime('%H:%M:%S')} {p} {c} {took:.1f} s\n")
        time.sleep(5)

m, a = sys.argv[1], sys.argv[2:]
if m == "snap": snap(a[0].rstrip("/"), a[1], [p for p in json.load(open(a[2])) if p[0] == "/"] if len(a) > 2 else None)
elif m == "diff": diff(*a)
elif m == "watch": watch(*a)
elif m == "main":   # QUICK_SKIP_HEAVY=1 (quick.sh, BJ Dec 30 2026): leave out the heavy database pages unless named; reading them jammed live
    heavy = {"/voyages", "/fleet", "/finder"} if os.environ.get("QUICK_SKIP_HEAVY") == "1" else set()
    json.dump(list(dict.fromkeys([p for p in MAIN if p != "/sitemap.xml" and p not in heavy] + ["/class/morris-frances"] + a[1:])), open(a[0], "w"))
else: sys.exit(2)
