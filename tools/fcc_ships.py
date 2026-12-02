#!/usr/bin/env python3
"""FCC ULS ship station licenses (l_ship.zip, public weekly bulk file) -> one CSV row per license that names an MMSI.

  python3 -I tools/fcc_ships.py bronze_local/fcc/dl/l_ship.zip OUT.csv

Reads only SH (ship: call sign, vessel name, USCG official number, MMSI) and HD (license status and dates).
The licensee (EN.dat, a person's name and address) is NEVER read.
Columns: official_number (leading zeros dropped), mmsi, call_sign, vessel_name, status (A active, E expired, C cancelled,
T terminated), grant_date, expired_date (yyyy-mm-dd), uls_id
"""
import csv, sys, zipfile

src, out = sys.argv[1], sys.argv[2]
z = zipfile.ZipFile(src)

def iso(d):  # "08/15/1995" -> "1995-08-15"
    return f"{d[6:10]}-{d[0:2]}-{d[3:5]}" if len(d) == 10 else ""

hd = {}
for line in z.read("HD.dat").decode("latin-1").splitlines():
    f = line.split("|")
    if len(f) > 8:
        hd[f[1]] = (f[5], iso(f[7]), iso(f[8]))
n = 0
with open(out, "w", newline="") as fh:
    w = csv.writer(fh)
    for line in z.read("SH.dat").decode("latin-1").splitlines():
        f = line.split("|")
        if len(f) < 22:
            continue
        on, mmsi = f[10].strip().lstrip("0"), f[21].strip()
        if not on or len(mmsi) != 9 or not mmsi.isdigit() or mmsi[0] not in "234567":
            continue
        st, granted, expires = hd.get(f[1], ("", "", ""))
        w.writerow([on, mmsi, f[4].strip(), f[9].strip(), st, granted, expires, f[1]])
        n += 1
print(f"{n} licenses with an MMSI -> {out}", file=sys.stderr)
