#!/usr/bin/env python3
"""Results that give no boat type (only sail number and yacht name) + that year's entry list (which does) -> one text for
tools/race_pdf.py: after each results line that names one of OUR hulls, the entry-list lines with the same name are added,
so race_pdf.py can check the type. Retired/finished still comes from the results line itself.
  python3 -I tools/race_join.py NAMES.csv RESULTS.txt ENTRIES.txt OUT.txt
"""
import csv, re, sys
names = {r["name"].strip().upper() for r in csv.DictReader(open(sys.argv[1], newline="")) if len(r["name"].strip()) >= 4}
res = open(sys.argv[2], encoding="utf-8", errors="replace").read().splitlines()
ent = open(sys.argv[3], encoding="utf-8", errors="replace").read().splitlines()
pat = lambda n: re.compile(r"(?<![A-Z0-9])" + re.escape(n) + r"(?![A-Z0-9])")
out = []
for line in res:
    out.append(line)
    up = line.upper()
    for n in names:
        if n in up and pat(n).search(up):
            out += ["    " + e for e in ent if pat(n).search(e.upper())][:2]
open(sys.argv[4], "w").write("\n".join(out) + "\n")
