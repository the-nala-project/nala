#!/bin/bash
# Cape Dory Yachts (sail and power) and Robinhood Marine join (BJ Dec 2 2026; migration 66 adds the builders, 25 ft floor).
# Reload the USCG file, recount the catalog, name the size groups through the console's own catalog action (as if BJ clicked):
#   sail  : Cape Dory 25, 26, 27, 28, 30, 31, 33, 36, 45 and Robinhood 33, 36
#   power : Cape Dory 40, 42 (BJ: "both power": the trawlers)
# The 28 group still mixes the sail 28 with the 28 Flybridge trawler (1984 on): split later by HIN/year. Then the registry fleet.
#   infra/envs/live/cape_dory.sh          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/cape_dory.sh   -> live (only on BJ's word)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@" 2>/dev/null; }
say "reload the USCG file and recount the catalog"
C uscg load --file bronze_local/uscg/vesdocNov26Rtab.txt --replace --commit | tail -1
C catalog --commit | grep -E 'clusters'
PORT=3097
cargo build -q --release --manifest-path code/Cargo.toml -p console
code/target/release/console --addr 127.0.0.1:$PORT > /dev/null 2>&1 &
CONSOLE=$!; trap 'kill $CONSOLE 2>/dev/null || true' EXIT
for i in $(seq 1 30); do curl -s -o /dev/null 127.0.0.1:$PORT/ && break; sleep 1; done
post() { curl -s -o /dev/null -w '%{http_code}' -X POST -H 'HX-Request: true' "127.0.0.1:$PORT/catalog/$1/$2" --data-urlencode "name=${3:-}"; }
say "name the groups"
psql "$DATABASE_URL" -X -qAt -F'|' -c "SELECT cluster_id, builder, length_ft FROM ref.design_cluster WHERE status = 'new'
   AND ((builder = 'Cape Dory Yachts' AND length_ft IN (25,26,27,28,30,31,33,36,40,42,45)) OR builder = 'Robinhood Marine') ORDER BY builder, length_ft" |
while IFS='|' read -r id b ft; do
  if [ "$b" = "Robinhood Marine" ]; then n="Robinhood $ft"; k=sail; else n="Cape Dory $ft"; k=$([ "$ft" = 40 ] || [ "$ft" = 42 ] && echo power || echo sail); fi
  echo "$n ($k): $(post "$id" $k "$n")"; done
psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT d.entity_id, a.attr, to_jsonb(a.val), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Dec 2 2026: the Cape Dory 40 and 42 are power trawlers', now()
  FROM core.entity d CROSS JOIN (VALUES ('vessel_type', 'power'), ('power_style', 'trawler'), ('hull_form', 'semi-displacement')) a(attr, val)
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label IN ('Cape Dory 40', 'Cape Dory 42')
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);
SQL
say "registry fleet"
C uscg fleet --commit | grep -E '^snapshot'
say "DONE"
