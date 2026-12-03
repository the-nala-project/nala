#!/bin/bash
# Load the builder/designer reference files as PROPOSED facts for BJ to accept in the curator console (References tab).
#   infra/envs/live/load_refs.sh            -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_refs.sh     -> live
# Files: data/builders.csv (yards: status active|defunct, location, website, services), data/reference/designers.csv (designer sites),
#        data/reference/designer_designs.csv (designer -> class, builder -> class), data/builder_lineage.csv (who got the
#        molds/plans). Re-running adds only what is not on file yet. Classes are never created here; builders and designers are.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
say "reference facts -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging) (proposed; BJ accepts them on the References tab)"
python3 -I - <<'PY' | psql "$DB" -X -q -v ON_ERROR_STOP=1
import csv
q = lambda s: "NULL" if s in (None, '') else "'" + str(s).replace("'", "''") + "'"
rows = lambda p: [{k: (v or '').strip() for k, v in r.items()} for r in csv.DictReader(open(p, newline='', encoding='utf-8-sig'))]
print("BEGIN;")
print("""CREATE TEMP TABLE party_in (label text PRIMARY KEY);
CREATE OR REPLACE FUNCTION pg_temp.party(l text) RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE id uuid;
BEGIN
  SELECT entity_id INTO id FROM core.entity WHERE entity_type = 'party' AND merged_into IS NULL AND lower(label) = lower(l) LIMIT 1;
  IF id IS NULL THEN
    SELECT c.entity_id INTO id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
     WHERE c.attribute = 'alias' AND lower(c.value_text) = lower(l) AND c.status <> 'rejected' AND c.recorded_to IS NULL LIMIT 1;
  END IF;
  IF id IS NULL THEN
    INSERT INTO core.entity (entity_type, label, created_by) VALUES ('party', l, 'reference') RETURNING entity_id INTO id;
    RAISE NOTICE 'new party: %', l;
  END IF;
  RETURN id;
END $$;
CREATE OR REPLACE FUNCTION pg_temp.fact(e uuid, a text, v text, by text, src text, nt text) RETURNS SETOF int LANGUAGE sql AS $$
  INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, locator, note)
  SELECT e, a, to_jsonb(v), by, 'agent', 'single_source', 'proposed', src, nt
   WHERE v IS NOT NULL AND v <> '' AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = e AND c.attribute = a
          AND lower(c.value_text) = lower(v) AND c.recorded_to IS NULL AND c.status <> 'rejected')
  RETURNING 1 $$;
CREATE OR REPLACE FUNCTION pg_temp.link(f uuid, t uuid, ty text, rl text, by text, src text, nt text) RETURNS SETOF int LANGUAGE sql AS $$
  INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, asserted_by, asserted_kind, confidence, status, locator, note)
  SELECT f, t, ty, rl, by, 'agent', 'single_source', 'proposed', src, nt
   WHERE f IS NOT NULL AND t IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = f AND r.to_entity = t
          AND r.rel_type = ty AND r.recorded_to IS NULL AND r.status <> 'rejected')
  RETURNING 1 $$;
CREATE TEMP TABLE n (what text);""")
def fact(party, attr, val, by, src='', note=''):
    print(f"INSERT INTO n SELECT {q(attr)} FROM pg_temp.fact(pg_temp.party({q(party)}), {q(attr)}, {q(val)}, {q(by)}, {q(src)}, {q(note)});")
for r in rows('data/builders.csv'):
    by = 'reference:bj' if "BJ's list" in r['note'] else 'reference:draft'
    note = (r['note'] + '; ' if r['note'] else '') + ('from BJ' if by == 'reference:bj' else 'draft from memory: check before accepting')
    fact(r['builder'], 'party_role', 'builder', by, '', note)
    if r['status'] in ('active', 'defunct'): fact(r['builder'], 'party_status', r['status'], by, r['website'], note)
    fact(r['builder'], 'location', r['location'], by, r['website'], note)
    fact(r['builder'], 'website', r['website'], by, r['website'], note)
    for s in [s.strip() for s in r['services'].split(';') if s.strip()]:
        fact(r['builder'], 'service_specialty', s, by, r['website'], note)
for r in rows('data/reference/designers.csv'):
    fact(r['designer'], 'party_role', 'naval_architect', 'reference:bj', r['website'], r['note'])
    if r['website']:
        fact(r['designer'], 'website', r['website'], 'reference:bj', r['website'], r['note'])
for r in rows('data/reference/designer_designs.csv'):
    host = r['source_url'].split('/')[2].replace('www.', '')
    d = f"(SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower({q(r['design'])}) LIMIT 1)"
    print(f"""DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower({q(r['design'])}))
  THEN RAISE NOTICE 'no class named %, skipped', {q(r['design'])}; END IF; END $$;""")
    print(f"INSERT INTO n SELECT 'designed' FROM pg_temp.link(pg_temp.party({q(r['designer'])}), {d}, 'designed', NULL, {q('reference:' + host)}, {q(r['source_url'])}, {q(r['note'])});")
    if r['builder']:
        print(f"INSERT INTO n SELECT 'built_by' FROM pg_temp.link({d}, pg_temp.party({q(r['builder'])}), 'built_by', NULL, {q('reference:' + host)}, {q(r['source_url'])}, {q(r['note'])});")
for r in rows('data/builder_lineage.csv'):
    by = 'reference:bj' if r['source'] == 'BJ' else 'reference:' + r['source_url'].split('/')[2].replace('www.', '')
    print(f"INSERT INTO n SELECT 'acquired' FROM pg_temp.link(pg_temp.party({q(r['to_builder'])}), pg_temp.party({q(r['from_builder'])}), 'acquired', {q(r['what'])}, {q(by)}, {q(r['source_url'])}, {q(r['story'])});")
    fact(r['to_builder'], 'party_role', 'builder', by, r['source_url'], 'named in a molds/plans story')
    fact(r['from_builder'], 'party_role', 'builder', by, r['source_url'], 'named in a molds/plans story')
print("\\echo 'proposed now:'")
print("SELECT what, count(*) FROM n GROUP BY 1 ORDER BY 1;")
print("COMMIT;")
PY
