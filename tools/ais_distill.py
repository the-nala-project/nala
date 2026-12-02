#!/usr/bin/env python3
"""Boil NOAA Marine Cadastre AIS day files down to one row per MMSI (bronze.ais_vessel, migration 50).

  python3 -I tools/ais_distill.py OUT.csv bronze_local/ais/AIS_2024_07_04.zip [more .zip ...]

For each MMSI: the most common non-empty name / call sign / IMO / type / class it broadcast, the most common non-zero
length / width / draft (meters), how many day files she appears in, and her first and last report (with that last position).
Only boat MMSIs (first digit 2-7) are kept.
"""
import csv, io, sys, zipfile
from collections import Counter, defaultdict

out, files = sys.argv[1], sys.argv[2:]
v = defaultdict(lambda: {k: Counter() for k in ("name", "cs", "imo", "type", "cls", "len", "wid", "dra")})
seen = defaultdict(set)
first, last = {}, {}

def num(s):
    try:
        x = float(s)
        return x if x > 0 else None
    except (TypeError, ValueError):
        return None

for f in files:
    tag = f.rsplit("/", 1)[-1].removesuffix(".zip")
    with zipfile.ZipFile(f) as z:
        name = next(n for n in z.namelist() if n.endswith(".csv"))
        with z.open(name) as raw:
            for r in csv.DictReader(io.TextIOWrapper(raw, encoding="utf-8", errors="replace")):
                m = r["MMSI"]
                if len(m) != 9 or not m.isdigit() or m[0] not in "234567":
                    continue
                d = v[m]
                for k, col in (("name", "VesselName"), ("cs", "CallSign"), ("imo", "IMO"), ("type", "VesselType"), ("cls", "TransceiverClass")):
                    x = (r[col] or "").strip()
                    if x:
                        d[k][x] += 1
                for k, col in (("len", "Length"), ("wid", "Width"), ("dra", "Draft")):
                    x = num(r[col])
                    if x:
                        d[k][x] += 1
                seen[m].add(tag)
                t = r["BaseDateTime"]
                if m not in first or t < first[m]:
                    first[m] = t
                if m not in last or t > last[m][0]:
                    last[m] = (t, r["LAT"], r["LON"])
    print(f"{tag}: {len(v)} boats so far", file=sys.stderr)

top = lambda c: c.most_common(1)[0][0] if c else ""
with open(out, "w", newline="") as fh:
    w = csv.writer(fh)
    for m, d in v.items():
        t, lat, lon = last[m]
        typ = top(d["type"])
        w.writerow([m, top(d["name"]), top(d["cs"]), top(d["imo"]), typ if typ.isdigit() else "",
                    top(d["len"]), top(d["wid"]), top(d["dra"]), top(d["cls"]), len(seen[m]),
                    first[m], t, lat, lon, " ".join(sorted(seen[m]))])
print(f"{len(v)} boats written to {out}", file=sys.stderr)
