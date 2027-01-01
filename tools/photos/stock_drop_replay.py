import sys, re, json, collections, importlib.util, urllib.request
import importlib.util as _u, sys as _s
_sp = _u.spec_from_file_location("ps", __file__.rsplit("/", 2)[0] + "/page_snap.py"); ps = _u.module_from_spec(_sp); _a = _s.argv; _s.argv = ["x", "main", "/dev/null"]
try: _sp.loader.exec_module(ps)
except SystemExit: pass
_s.argv = _a
BASE = "https://yachtpedigree.com"
def items(html):
    p = ps.Page(BASE); p.feed(html); p.flush(); return p.items
def meter(h):
    old = '<h2>More by the designer</h2>' in h
    new = bool(re.search(r'<figure class="banner[^"]*"><(img src="/img/|a href="#watch")', h))
    if old == new: return h
    m = re.search(r'<span style="width:(\d+)%"></span></div>\s*<p><b>(\d+)% complete</b> · (\d+) of (\d+) sections', h)
    if not m: return h
    done, tot = int(m.group(3)) + (1 if new else -1), int(m.group(4)); pct = 100 * done // tot
    return h[:m.start()] + f'<span style="width:{pct}%"></span></div>\n        <p><b>{pct}% complete</b> · {done} of {tot} sections' + h[m.end():]
def strip(h):
    h = meter(h)
    # stock banner (src /stock/...) goes; the class's own picture (/img/) and a film frame stay
    h = re.sub(r'<figure class="banner"><img src="/stock/.*?</figure>', '', h, count=1, flags=re.S)
    h = re.sub(r'<h2>More by the designer</h2><p class="muted">The designer\'s other work\. Not this boat\.</p><div class="gallery">.*?</figcaption></figure></div>', '', h, count=1, flags=re.S)
    return h
def one(path):
    out=[]
    st, b = ps.get(BASE + path); h = b.decode()
    a, z = items(h), items(strip(h))
    for k, n in sorted(a.items()):
        m = z.get(k, 0)
        if m < n: out.append(f"{path} {k}" + ("" if m == 0 else f" (was {n} times, now {m})"))
    return out
if __name__ == "__main__":
    import concurrent.futures as cf
    paths=[l.strip() for l in open(sys.argv[1])]
    with cf.ThreadPoolExecutor(1)   # one at a time: 8 slowed the live site (Dec 31 2026) as ex:
        for o in ex.map(one, paths): print("\n".join(o)) if o else None
