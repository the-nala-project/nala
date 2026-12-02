#!/usr/bin/env python3
"""Published race results (text pulled from the PDFs) -> the CSV that infra/envs/live/load_race_results.sh loads.

  python3 -I tools/race_pdf.py NAMES.csv OUT.csv YEAR=FILE.txt [YEAR=FILE.txt ...]

NAMES.csv: name,design (our hull names and their class label). Layouts differ year to year, so instead of parsing every
table this looks, line by line, for one of OUR hull names as whole words, with a yacht-type code on the same line (or the
next three) that fits her class: the same length number and a matching builder/model word ("BER40", "Bermuda 40", "SWN44",
"Cal 40"). It keeps only: race, year, yacht, sail number (when the line starts with one), the class label, division, class
place, finished. Skippers, owners, clubs and crews (people) are never written. Every row is still only a PROPOSAL: BJ
accepts matches on the console's Races tab.
"""
import csv, os, re, sys

# RACE and SRC (the publisher) come from the environment for races other than the Newport Bermuda Race
RACE = os.environ.get("RACE", "Newport Bermuda Race")
SRC = os.environ.get("SRC", "bermudarace.com results")
skel = lambda w: (w[:1] + re.sub(r"[AEIOU]", "", w[1:])).upper()          # Swan -> SWN, Bermuda -> BRMD
STOP = {"THE", "OF", "AND", "SEA", "SEAS", "WIND", "STAR", "BLUE", "LADY", "SPIRIT", "MAGIC", "DREAM", "FREEDOM", "LIBERTY"}

def class_sig(label):
    n = re.findall(r"\b(\d{2})\b", label)
    words = [w.upper() for w in re.findall(r"[A-Za-z]{3,}", label)]
    return (n[-1] if n else None, words)

def type_fits(text, sig):
    num, words = sig
    if not num: return False
    for tok in re.findall(r"\b([A-Za-z&]{2,}[- ]?)(\d{2})(?:[A-Za-z]*)\b", text):
        alpha, n = tok[0].strip(" -").upper(), tok[1]
        if n != num: continue
        for w in words:
            if w.startswith(alpha[:3]) or skel(w).startswith(skel(alpha)[:3]) or alpha.startswith(w[:3]):
                return True
    return False

def main():
    names_csv, out = sys.argv[1], sys.argv[2]
    ours = {}
    for r in csv.DictReader(open(names_csv, newline="")):
        nm = r["name"].strip().upper()
        if len(nm) >= 4 and nm not in STOP and not nm.isdigit():
            ours.setdefault(nm, set()).add(r["design"].strip())
    # a boat named like a builder or model ("Hinckley", "Sabre") would match the yacht-type column of other boats: left out
    class_words = {w.upper() for ds in ours.values() for d in ds for w in re.findall(r"[A-Za-z]{3,}", d)}
    ours = {nm: ds for nm, ds in ours.items() if not (set(nm.split()) & class_words)}
    pats = {nm: re.compile(r"(?<![A-Z0-9])\*?" + re.escape(nm) + r"(?![A-Z0-9])") for nm in ours}
    rows, seen = [], set()
    for arg in sys.argv[3:]:
        year, path = arg.split("=", 1)
        src = f"{SRC}, {os.environ.get('SRCFILE') or path.rsplit('/', 1)[-1].replace('.txt', '.pdf')}"
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
        division = None
        for i, line in enumerate(lines):
            up = line.upper()
            if re.match(r"^\s*(IMSCR |ORR |IRC |PHRF |CRUISER |ST\.? DAVID|GIBBS HILL|DOUBLE|FINISTERRE|SUPERYACHT|OPEN )?.*(CLASS|DIVISION)\s*[0-9A-Z]{0,3}\s*$", up) and len(up) < 60:
                division = line.strip().title()
            for nm, pat in pats.items():
                if not pat.search(up): continue
                ctx = " ".join(lines[i:i + 4])
                for design in ours[nm]:
                    if not type_fits(ctx, class_sig(design)): continue
                    key = (year, nm, design)
                    if key in seen: continue
                    seen.add(key)
                    finished = not re.search(r"\b(DNF|RET|DSQ|DNS|RETIRED)\b", up)
                    m = re.search(r"\d+-\s?\d+-\s?\d+\s+(\d{1,3})\s+(\d{1,3})\s*$", line)   # scorer layout: corrected time, then CLS FLT
                    place = int(m.group(1)) if (m and finished) else None
                    sail = re.match(r"^\s*([A-Z]{0,3}\s?\d{2,6})\s+\*", line)          # only the scorer's "SAILNO *NAME" layout
                    div = "" if not division or re.fullmatch(r"(?i)class( \d+)?|division", division) else division.replace("Division: ", "")
                    rows.append([RACE, year, nm.title(), sail.group(1).strip() if sail else "", design, div, place if place else "", "", "true" if finished else "false", src])
    with open(out, "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["race", "year", "yacht", "sail_no", "design", "division", "place_div", "place_all", "finished", "source"])
        w.writerows(rows)
    print(f"{len(rows)} results for our hulls -> {out}", file=sys.stderr)

if __name__ == "__main__":
    main()
