#!/bin/bash
# Egg Harbor Yachts joins the power side (BJ Dec 2 2026; migration 65 adds the builder). Reload the USCG file (now keeps
# Egg Harbor's boats), recount the catalog, name each Egg Harbor size group as a power class "Egg Harbor <ft>" through the
# console's own catalog action (as if BJ clicked it), give the classes a default style, then run the registry fleet.
#   infra/envs/live/egg_harbor.sh          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/egg_harbor.sh   -> live (only on BJ's word)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@"; }
say "reload the USCG file and recount the catalog"
C uscg load --file bronze_local/uscg/vesdocNov26Rtab.txt --replace --commit | tail -2
C catalog --commit | grep -E 'clusters'
PORT=3097
cargo build -q --release --manifest-path code/Cargo.toml -p console
code/target/release/console --addr 127.0.0.1:$PORT > /dev/null 2>&1 &
CONSOLE=$!; trap 'kill $CONSOLE 2>/dev/null || true' EXIT
for i in $(seq 1 30); do curl -s -o /dev/null 127.0.0.1:$PORT/ && break; sleep 1; done
post() { curl -s -o /dev/null -w '%{http_code}' -X POST -H 'HX-Request: true' "127.0.0.1:$PORT/catalog/$1/$2" --data-urlencode "name=${3:-}"; }
say "name Egg Harbor's size groups as power classes"
psql "$DATABASE_URL" -X -qAt -F'|' -c "SELECT cluster_id, length_ft FROM ref.design_cluster WHERE status = 'new' AND builder = 'Egg Harbor Yachts' ORDER BY length_ft" |
while IFS='|' read -r id ft; do echo "Egg Harbor $ft: $(post "$id" power "Egg Harbor $ft")"; done
say "default style: sportfisherman / convertible (BJ adjusts any in the console)"
psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT d.entity_id, a.attr, to_jsonb(a.val), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'Egg Harbor: sportfishermen and convertibles (BJ Dec 2 2026)', now()
  FROM core.entity d CROSS JOIN (VALUES ('vessel_type', 'power'), ('power_style', 'sportfisherman'), ('hull_form', 'planing')) a(attr, val)
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label ~ '^Egg Harbor [0-9]+$'
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);
SQL
say "registry fleet"
C uscg fleet --commit | grep -E '^snapshot'
psql "$DATABASE_URL" -X -At -F' | ' -c "SELECT design, hulls_on_file FROM gold.design_production WHERE design ~ '^Egg Harbor' ORDER BY hulls_on_file DESC LIMIT 30"
say "DONE"
