#!/usr/bin/env python3
"""Boil NOAA Marine Cadastre AIS day files down to one row per boat per day (bronze.ais_position, migration 51).

  python3 -I tools/ais_positions.py OUT.csv MMSI_LIST.txt WORKDIR 2025-01-03 [2025-01-06 ...]

Each day (~250 MB, csv.zst; needs curl and zstd) is read as it downloads; nothing big is kept. Exit 1 if a day failed.
Kept: rows of the MMSIs in MMSI_LIST (our matched boats) and of every boat broadcasting type 36 (sailing) or 37 (pleasure),
so later matches need no new download. Per boat per day: number of fixes, first and last fix, top speed, and her
"night spot" = the fix nearest 08:00 UTC (3-4 am on the US east coast, midnight on the west), i.e. where she slept.
Days before AIS_OURS_ONLY_BEFORE (default 2025-01-01; BJ Dec 9 2026) keep only our matched boats, so such a day may rightly
give no rows. OUT is appended to, one finished day at a time, and every finished day is listed in OUT.days as
"day,rows,ours_only" (bronze.ais_day); days already listed are skipped, so a stopped run just resumes. No new day is started
after AIS_BUDGET seconds (default 9000), so a run always ends inside the job's 4 hours; the rest waits for the next run.
"""
import csv, io, os, subprocess, sys, time
from datetime import datetime

out, listf, work, days = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
ours = {l.strip() for l in open(listf) if l.strip()}
cutoff = os.environ.get("AIS_OURS_ONLY_BEFORE", "2025-01-01")
budget = int(os.environ.get("AIS_BUDGET", "9000"))
start = time.monotonic()
done = set()
if os.path.exists(out + ".days"):
    with open(out + ".days") as fh:
        done = {r[0] for r in csv.reader(fh) if r}
URL = os.environ.get("AIS_URL", "https://noaaocm.blob.core.windows.net/ais/csv2/csv{y}/ais-{d}.csv.zst")   # NOAA moved them here from coast.noaa.gov in 2026
bad = 0

def secs(t):  # "2024-07-04T08:01:02" -> seconds into the day
    return int(t[11:13]) * 3600 + int(t[14:16]) * 60 + int(t[17:19])

for day in days:
    if day in done:
        print(f"{day}: already done", file=sys.stderr); continue
    if time.monotonic() - start > budget:
        print(f"{day}: out of time, left for the next run", file=sys.stderr, flush=True); break
    only_ours = day < cutoff
    dl = subprocess.Popen(["curl", "-sf", "-m", "3000", URL.format(y=day[:4], d=day)], stdout=subprocess.PIPE)
    un = subprocess.Popen(["zstd", "-dcq"], stdin=dl.stdout, stdout=subprocess.PIPE)
    dl.stdout.close()
    b, why, read = {}, "", 0
    try:
        for r in csv.DictReader(io.TextIOWrapper(un.stdout, encoding="utf-8", errors="replace")):
            read += 1
            m = r["mmsi"]
            if m not in ours and (only_ours or r["vessel_type"] not in ("36", "37")):
                continue
            t = (r["base_date_time"] or "").replace(" ", "T")
            try:
                lat, lon, sog = float(r["latitude"]), float(r["longitude"]), float(r["sog"] or 0)
                gap = abs(secs(t) - 8 * 3600)
            except (ValueError, TypeError):
                continue
            if t[:10] != day or not (-90 <= lat <= 90 and -180 <= lon <= 180):
                continue
            d = b.get(m)
            if d is None:
                b[m] = d = {"n": 0, "f": (t, lat, lon), "l": (t, lat, lon), "sog": 0.0, "night": (10**9, lat, lon)}
            d["n"] += 1
            if t < d["f"][0]: d["f"] = (t, lat, lon)
            if t > d["l"][0]: d["l"] = (t, lat, lon)
            if sog < 60: d["sog"] = max(d["sog"], sog)
            if gap < d["night"][0]: d["night"] = (gap, lat, lon)
    except (KeyError, csv.Error) as e:
        why = f", columns changed? {e!r}"; un.kill(); dl.kill()
    un.stdout.close()
    if un.wait() or dl.wait() or not read or (not b and not only_ours) or why:   # a cut-off download never counts as a day
        dl.wait()
        print(f"{day}: failed (curl {dl.returncode}, zstd {un.returncode}{why}), skipped", file=sys.stderr, flush=True); bad = 1; continue
    with open(out, "a", newline="") as fh:
        w = csv.writer(fh)
        for m, d in b.items():
            w.writerow([m, day, d["n"], d["f"][0], d["f"][1], d["f"][2], d["l"][0], d["l"][1], d["l"][2],
                        d["night"][1], d["night"][2], round(d["sog"], 1), 1 if m in ours else 0])
    with open(out + ".days", "a", newline="") as fh:   # only after the day's rows are written
        csv.writer(fh).writerow([day, len(b), 1 if only_ours else 0])
    print(f"{day}: {len(b)} boats ({sum(m in ours for m in b)} ours) {datetime.now():%H:%M}", file=sys.stderr, flush=True)
sys.exit(bad)
