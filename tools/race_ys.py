#!/usr/bin/env python3
"""YachtScoring public results (the JSON its own results pages read: api.yachtscoring.com/v1/public/event/ID/cumulative-result)
-> the CSV that infra/envs/live/load_race_results.sh loads.

  python3 -I tools/race_ys.py NAMES.csv OUT.csv "RACE NAME|YEAR|FILE.json" [...]

Each boat has name, design ("Hinckley B-40"), sail number, class and finish records. A boat is kept only when its name is one
of OUR hull names and its design fits her class (the same test as tools/race_pdf.py). Kept: race, year, yacht, sail number,
the class label, class name, place in class, finished. Owners, skippers and crew names are in the feed and are NEVER written.
Every row is only a PROPOSAL: BJ accepts matches on the console's Races tab.
"""
import csv, importlib.util, json, os, sys

spec = importlib.util.spec_from_file_location("race_pdf", os.path.join(os.path.dirname(os.path.abspath(__file__)), "race_pdf.py"))
rp = importlib.util.module_from_spec(spec); spec.loader.exec_module(rp)
here = os.path.dirname(os.path.abspath(__file__))
spec2 = importlib.util.spec_from_file_location("race_html", os.path.join(here, "race_html.py"))
rh = importlib.util.module_from_spec(spec2); spec2.loader.exec_module(rh)

def main():
    ours = rh.ours_from(sys.argv[1])
    rows, seen = [], set()
    for arg in sys.argv[3:]:
        race, year, path = arg.split("|")
        d = json.load(open(path))
        for circle in d.get("data", []):
            for div in circle.get("divisions", []):
                for cl in div.get("classes", []):
                    boats = cl.get("boats", [])
                    for i, b in enumerate(boats):
                        nm = (b.get("name") or "").strip().upper()
                        ds = ours.get(nm)
                        if not ds: continue
                        for design in ds:
                            if not rp.type_fits(b.get("design") or "", rp.class_sig(design)): continue
                            key = (race, year, nm, design)
                            if key in seen: continue
                            seen.add(key)
                            recs = b.get("records") or []
                            finished = any((r.get("finishStatus") or "AOK") == "AOK" for r in recs) if recs else True
                            sail = " ".join(x for x in [b.get("sailPrefix") or "", b.get("sailNumber") or ""] if x).strip()
                            rows.append([race, year, nm.title(), sail, design, (cl.get("className") or "").strip(),
                                         i + 1 if finished else "", "", "true" if finished else "false", f"yachtscoring.com {year} {race} results"])
    with open(sys.argv[2], "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["race", "year", "yacht", "sail_no", "design", "division", "place_div", "place_all", "finished", "source"])
        w.writerows(rows)
    print(f"{len(rows)} results for our hulls -> {sys.argv[2]}", file=sys.stderr)

if __name__ == "__main__":
    main()
