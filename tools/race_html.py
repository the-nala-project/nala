#!/usr/bin/env python3
"""Marblehead to Halifax Ocean Race results (the race site's yearly results pages) -> the CSV that
infra/envs/live/load_race_results.sh loads.

  python3 -I tools/race_html.py NAMES.csv OUT.csv YEAR=PAGE.html [YEAR=PAGE.html ...]

Pages: https://www.marbleheadtohalifax.com/about/results/YEAR-results/ (2013 on; no race in 2021). Each scoring division
is a table: Pts Div | Cls (class place) | [Sail] | Boat | Type (a code like "Ber40") | Captain | ... A boat is kept only when
its name is one of OUR hull names and its type code fits her class (the same test as tools/race_pdf.py). Kept: race, year,
yacht, sail number, the class label, division, class place, finished. Captains (people) are never written. Every row is
only a PROPOSAL: BJ accepts matches on the console's Races tab.
"""
import csv, html, importlib.util, os, re, sys

spec = importlib.util.spec_from_file_location("race_pdf", os.path.join(os.path.dirname(os.path.abspath(__file__)), "race_pdf.py"))
rp = importlib.util.module_from_spec(spec); spec.loader.exec_module(rp)

RACE = "Marblehead to Halifax Ocean Race"
# the scoring divisions; team, club and trophy tables repeat the same boats and are skipped
DIVS = {"irc", "orr", "phrf", "phrfspin", "phrfcruise", "orrcruise", "multihull", "orrdh", "phrfdh"}
cell = lambda s: re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", s))).strip()

def ours_from(path):
    ours = {}
    for r in csv.DictReader(open(path, newline="")):
        nm = r["name"].strip().upper()
        if len(nm) >= 4 and nm not in rp.STOP and not nm.isdigit():
            ours.setdefault(nm, set()).add(r["design"].strip())
    class_words = {w.upper() for ds in ours.values() for d in ds for w in re.findall(r"[A-Za-z]{3,}", d)}
    return {nm: ds for nm, ds in ours.items() if not (set(nm.split()) & class_words)}

def main():
    names_csv, out = sys.argv[1], sys.argv[2]
    ours = ours_from(names_csv)
    rows, seen = [], set()
    for arg in sys.argv[3:]:
        year, path = arg.split("=", 1)
        src = f"marbleheadtohalifax.com {year} results"
        page = open(path, encoding="utf-8", errors="replace").read()
        for sec in re.split(r'(?=<h3 id=")', page)[1:]:
            sid = re.match(r'<h3 id="([^"]+)"', sec).group(1)
            if sid not in DIVS: continue
            divname = cell(re.search(r"<h3[^>]*>(.*?)</h3>", sec, re.S).group(1))
            cols, sub = None, None
            for tr in re.findall(r"<tr[^>]*>(.*?)</tr>", sec, re.S):
                ths = [cell(x) for x in re.findall(r"<th[^>]*>(.*?)</th>", tr, re.S)]
                if ths: cols = [h.lower() for h in ths]; continue
                tds = [cell(x) for x in re.findall(r"<td[^>]*>(.*?)</td>", tr, re.S)]
                if len(tds) == 1 and tds[0]: sub = tds[0]; continue      # a class row, e.g. "ORR-1"
                if not cols or len(tds) < len(cols) - 1: continue
                get = lambda *ks: next((tds[cols.index(k)] for k in ks if k in cols and cols.index(k) < len(tds)), "")
                boat, typ = get("boat", "yacht").upper(), get("type", "design", "boat type")
                ds = ours.get(boat)
                if not ds: continue
                for design in ds:
                    if not rp.type_fits(typ, rp.class_sig(design)): continue
                    key = (year, boat, design)
                    if key in seen: continue
                    seen.add(key)
                    pts = get("pts div")
                    finished = not re.search(r"\b(DNF|RET|DSQ|DNS|DNC|OCS)\b", pts.upper())
                    cls = get("cls")
                    place = int(cls) if (finished and cls.isdigit()) else ""
                    div = sub if sub and len(sub) <= 20 else divname.replace(" Division", "")
                    rows.append([RACE, year, boat.title(), get("sail", "sail #"), design, div, place, "", "true" if finished else "false", src])
    with open(out, "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["race", "year", "yacht", "sail_no", "design", "division", "place_div", "place_all", "finished", "source"])
        w.writerows(rows)
    print(f"{len(rows)} results for our hulls -> {out}", file=sys.stderr)

if __name__ == "__main__":
    main()
