#!/bin/bash
# Load the USCG boating accident records (BARD, FOIA release 2009-2023) into bronze.accident (migration 48).
#   infra/envs/live/load_accidents.sh            -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_accidents.sh     -> live
# Reads the CSVs exported from the .accdb files in bronze_local/bard (mdb-export; see the README there).
# Keeps only boats with a documentation number or a HIN, and only boat + accident fields: never operator age, gender,
# alcohol, BAC or the narrative. Replaces the whole table each run (one transaction), so it is safe to re-run.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
DIR=bronze_local/bard
ls "$DIR"/vessels_*.csv "$DIR"/accidents_*.csv >/dev/null 2>&1 || die "no CSVs in $DIR: export them first (mdb-export <file>.accdb ReleasableVessels > vessels_<years>.csv)"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
OUT=$(mktemp -t accidents).csv
python3 -I - "$DIR" "$OUT" <<'PY'
import csv, glob, re, sys, datetime
csv.field_size_limit(10**9)
d, out = sys.argv[1], sys.argv[2]
norm = lambda s: re.sub(r'[^A-Za-z0-9]', '', s or '').upper()
def date(s):
    try: return datetime.datetime.strptime((s or '').split(' ')[0], '%m/%d/%y').date().isoformat()
    except ValueError: return ''
def num(s):
    try: return str(float(s))
    except (TypeError, ValueError): return ''
def year(s):
    return s if (s or '').isdigit() and 1900 < int(s) < 2100 else ''
acc = {}
for f in glob.glob(f"{d}/accidents_*.csv"):
    for r in csv.DictReader(open(f, encoding='utf-8', errors='replace')):
        acc[r['BARDID']] = r
w = csv.writer(open(out, 'w', newline=''))
n = 0
seen = set()
for f in glob.glob(f"{d}/vessels_*.csv"):
    for r in csv.DictReader(open(f, encoding='utf-8', errors='replace')):
        doc, hin = norm(r['DocumentNumber']).lstrip('0'), norm(r['HIN'])
        if not doc and len(hin) < 10: continue
        a = acc.get(r['BARDID']) or {}
        yr = r.get('Year') or a.get('Year') or (re.findall(r'-(\d{4})-', r['BARDID']) or [''])[0]
        if not yr: continue
        key = (r['BARDID'], yr, r['VesselID'])
        if key in seen: continue
        seen.add(key)
        j = lambda *ks: '; '.join(dict.fromkeys(x.strip() for x in (r.get(k) or '' for k in ks) if x.strip()))
        w.writerow([r['BARDID'], yr, r['VesselID'], date(a.get('Date')), a.get('State', ''), a.get('NameOfBodyOfWater', ''),
                    j('VesselEvent1', 'VesselEvent2', 'VesselEvent3', 'OtherVesselEvent'),
                    j('VesselCause1', 'VesselCause2', 'VesselCause3', 'OtherVesselCause', 'VesselEquipmentFailure', 'VesselMachineryFailure'),
                    (r.get('VesselDamageDescription') or '').strip()[:1000], num(a.get('TotalDamage')),
                    'true' if r.get('VesselaCompleteLoss') == '-1' else 'false',
                    doc, hin if len(hin) >= 10 else '', (r.get('VesselName') or '').strip(), (r.get('Manufacturer') or '').strip(),
                    (r.get('Model') or '').strip(), year(r.get('ModelYear')), (r.get('VesselType') or '').strip(), num(r.get('Length'))])
        n += 1
print(f"{n} boat-accident rows with a documentation number or HIN", file=sys.stderr)
PY
say "accidents -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<SQL
BEGIN;
TRUNCATE bronze.accident;
\copy bronze.accident (bard_id, year, vessel_id, accident_date, state, water, events, causes, damage, total_damage, vessel_lost, doc_no, hin, vessel_name, manufacturer, model, model_year, vessel_type, length_ft) FROM '$OUT' WITH (FORMAT csv, NULL '')
COMMIT;
SELECT count(*) AS rows,
       (SELECT count(DISTINCT e.entity_id) FROM core.entity e WHERE e.entity_type = 'hull' AND e.merged_into IS NULL
           AND EXISTS (SELECT 1 FROM gold.hull_accidents(e.entity_id))) AS our_hulls_with_accidents
  FROM bronze.accident;
SQL
rm -f "$OUT"
