#!/bin/bash
# Tartan joins: the Tartan 37 and Tartan 40 classes get their USCG boats (BJ Dec 11 2026: "add the class builder and boats";
# "T37 S&S, T40 S&S, two different models of the Tartan builder"; "looks good, roll up a release and push it").
#   1. migrations 91-94: builder aliases (Union Yacht -> Little Harbor, Hinkley -> Hinckley, Tartan's old yard names
#      Douglass & McLeod / Navstar / Fairport) and the USCG Hull Shape column (sailboats by hull shape, not only propulsion)
#   2. USCG Nov 2026 file, ADD ONLY (keeps every row, adds the missing boats; never --replace on live)
#   3. catalog recount; Tartan 37 ft group split at 2000 (2000 on stays unnamed, the 1999 rule);
#      40 ft group split at 2000 and at 1984 (Tartan 40 = 1984-99; the 1972-83 ~40 ft boats are other Tartans, left unnamed)
#   4. name the two groups through the console's own catalog action; Tartan 40 designer = Sparkman & Stephens
#   5. registry fleet (attaches USCG boats to named classes: adds hulls, removes none)
#      also: Tartan Marine still in business, Tartan 37 class video (data/curation/tartan_release_2026-12-11.sql)
#      and Morris 38: five 1994-97 boats off "Morris 37" (data/curation/morris38_2026-12-11.sql)
#   6. length and beam for Tartan 37 and 40 only (median of their USCG group); no site-wide class_figures refresh
# Safe to re-run. Adds only.
#   infra/envs/live/tartan.sh          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/tartan.sh   -> live (only on BJ's word)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup after
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
cargo build -q --release --manifest-path code/Cargo.toml -p collector -p console
C() { code/target/release/collector "$@"; }
Q() { psql "$DATABASE_URL" -X -qAt -v ON_ERROR_STOP=1 "$@"; }

say "1. migrations"
sqlx migrate run --source db/migrations
Q -c "SELECT 'migration ' || max(version) FROM _sqlx_migrations"

say "2. USCG file, add only"
C uscg load --file bronze_local/uscg/vesdocNov26Rtab.txt --add --commit | tail -3

say "3. catalog and Tartan splits"
C catalog --commit | grep -E 'clusters' || true
split() {  # $1 length, $2 year: split the Tartan group of that length that spans the year
  local id; id=$(Q -c "SELECT cluster_id FROM ref.design_cluster WHERE builder = 'Tartan Marine' AND length_ft = $1
                         AND year_min < $2 AND year_max >= $2 ORDER BY boats DESC LIMIT 1")
  if [ -n "$id" ]; then echo "split $1 ft group $id at $2 -> $(Q -c "SELECT ref.split_design_cluster($id, $2, 'curator:bj')")"
  else echo "$1 ft already split at $2"; fi; }
split 37 2000; split 40 2000; split 40 1984
C catalog --commit | grep -E 'clusters' || true

say "4. name the groups"
PORT=3097
code/target/release/console --addr 127.0.0.1:$PORT > /dev/null 2>&1 &
CONSOLE=$!; trap 'kill $CONSOLE 2>/dev/null || true' EXIT
for i in $(seq 1 30); do curl -s -o /dev/null 127.0.0.1:$PORT/ && break; sleep 1; done
post() { curl -s -o /dev/null -w '%{http_code}' -X POST -H 'HX-Request: true' "127.0.0.1:$PORT/catalog/$1/$2" --data-urlencode "name=${3:-}"; }
name() {  # $1 length, $2 from year, $3 name
  local id; id=$(Q -c "SELECT cluster_id FROM ref.design_cluster WHERE builder = 'Tartan Marine' AND length_ft = $1
                         AND year_min <= $2 AND year_max >= $2 ORDER BY boats DESC LIMIT 1")
  [ -n "$id" ] || die "no Tartan $1 ft group for $2"
  if [ "$(Q -c "SELECT status FROM ref.design_cluster WHERE cluster_id = $id")" = sail ]; then echo "$3: already named ($id)"
  else echo "$3 ($id): $(post "$id" sail "$3")"; fi; }
name 37 1990 "Tartan 37"; name 40 1990 "Tartan 40"
kill $CONSOLE 2>/dev/null || true
Q -f data/curation/tartan_designer_2026-12-11.sql
Q -f data/curation/tartan_release_2026-12-11.sql
Q -f data/curation/morris38_2026-12-11.sql

say "5. registry fleet"
C uscg fleet --commit | tail -4

say "6. Tartan 37 and 40 length and beam"
Q <<'SQL'
INSERT INTO core.claim (entity_id, attribute, value, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT DISTINCT ON (c.design_id, a.attr) c.design_id, a.attr, to_jsonb(round(a.v::numeric, 2)),
       format('median of %s boats registered with the U.S. Coast Guard', c.boats), 'computed', 'class_proxy', 'computed:class_figures',
       'system', 'proxy', 'accepted', 'computed:class_figures', now(), 'class figure from our own records (infra/envs/live/tartan.sh)', now(),
       format('median of %s boats registered with the U.S. Coast Guard', c.boats)
  FROM ref.design_cluster c JOIN core.entity d ON d.entity_id = c.design_id AND d.merged_into IS NULL AND d.label IN ('Tartan 37', 'Tartan 40')
 CROSS JOIN LATERAL (VALUES ('beam_ft', c.median_beam), ('loa_ft', c.median_len)) a(attr, v)
 WHERE c.status = 'sail' AND c.boats >= 3 AND a.v > 0
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.design_id AND x.attribute = a.attr AND x.recorded_to IS NULL AND x.status = 'accepted')
 ORDER BY c.design_id, a.attr, c.boats DESC;
SELECT d.label || ': ' || count(r.*) || ' boats'
  FROM core.entity d LEFT JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
                     AND r.status <> 'rejected'
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label IN ('Tartan 37', 'Tartan 40', 'Morris 38') GROUP BY d.label ORDER BY 1;
SQL
say "DONE"
