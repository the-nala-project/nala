#!/bin/bash
# One-off on LIVE after Release 2 (BJ Nov 30): name the power brands' catalog groups (A), keep only Burger's yachts, give the
# new power designs a default style, then run the registry fleet so the power classes fill. Sabre groups are left for BJ.
# Decisions go through the curator console's own actions (as if BJ clicked them), so they export with the curation replay.
#   infra/envs/live/power_catalog_and_fleet.sh       Log: ~/nala-backups/power_fleet_<time>.log
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # SOP: backup before and after
LOG="$BK/power_fleet_$(date +%Y-%m-%d_%H%M).log"; exec > >(tee -a "$LOG") 2>&1
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url nala)
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@"; }
PORT=3098
cargo build -q --release --manifest-path code/Cargo.toml -p console
code/target/release/console --addr 127.0.0.1:$PORT > "$BK/power_fleet_console.log" 2>&1 &
CONSOLE=$!; trap 'kill $CONSOLE 2>/dev/null || true' EXIT
for i in $(seq 1 30); do curl -s -o /dev/null 127.0.0.1:$PORT/ && break; sleep 1; done
post() { curl -s -o /dev/null -w '%{http_code}' -X POST -H 'HX-Request: true' "127.0.0.1:$PORT/catalog/$1/$2" --data-urlencode "name=${3:-}"; }

say "A: power brands' groups -> power designs named '<builder> <length>'"
psql "$DATABASE_URL" -X -qAt -F'|' -c "SELECT cluster_id, builder, length_ft FROM ref.design_cluster
   WHERE status = 'new' AND builder IN ('Hatteras Yachts','Viking Yachts','Bertram Yachts','Grand Banks','Hunt Yachts','Fleming Yachts','Back Cove Yachts','Palm Beach Motor Yachts')
   ORDER BY builder, length_ft" | while IFS='|' read -r id b ft; do
  short=$(echo "$b" | sed -E 's/ (Yachts|Motor Yachts)$//'); echo "$b $ft -> $short $ft: $(post "$id" power "$short $ft")"; done

say "Burger: yachts named, work boats (mostly non-recreational registrations) skipped"
psql "$DATABASE_URL" -X -qAt -F'|' -c "SELECT c.cluster_id, c.length_ft,
       (SELECT round(100.0 * count(*) FILTER (WHERE v.service ~* 'recreat') / nullif(count(*), 0)) FROM bronze.uscg_vessel v
         WHERE upper(coalesce(v.builder,'') || coalesce(v.shipyard,'')) ~ 'BURGER' AND round(v.length_ft) = c.length_ft)
  FROM ref.design_cluster c WHERE c.status = 'new' AND c.builder = 'Burger Boat Company' ORDER BY 2" | while IFS='|' read -r id ft rec; do
  if [ "${rec:-0}" -ge 50 ]; then echo "Burger $ft (${rec}% recreational) -> Burger $ft: $(post "$id" power "Burger $ft")"
  else echo "Burger $ft (${rec:-0}% recreational) -> skip: $(post "$id" skip)"; fi; done
kill $CONSOLE 2>/dev/null || true

say "default power styles (curator facts; BJ adjusts any in the console)"
psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, 'power_style', to_jsonb(s.style), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Nov 30: default style for the brand', now(), 'default for ' || s.brand
  FROM (VALUES ('Viking', 'sportfisherman'), ('Bertram', 'sportfisherman'), ('Grand Banks', 'trawler'), ('Hunt', 'downeast'),
               ('Back Cove', 'downeast'), ('Fleming', 'trawler'), ('Burger', 'motor yacht')) s(brand, style)
  JOIN core.entity d ON d.entity_type = 'design' AND d.merged_into IS NULL AND d.label ~ ('^' || s.brand || ' [0-9]+$')
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = 'power_style' AND c.recorded_to IS NULL AND c.status <> 'rejected');
SQL

say "recount the catalog, then the registry fleet (BJ: run now, he fixes the Sabre groups after)"
C catalog --commit | grep clusters
C uscg fleet --commit | grep -E '^snapshot'
C canada fleet --commit | grep -E '^CA-TC'

say "DONE"
psql "$DATABASE_URL" -X -c "SELECT (SELECT count(*) FROM core.entity WHERE entity_type='hull' AND merged_into IS NULL) AS hulls,
  (SELECT count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL) AS designs,
  (SELECT count(*) FROM ref.design_cluster WHERE status = 'power') AS power_groups, (SELECT count(*) FROM ref.design_cluster WHERE status = 'new') AS still_new"
for p in / /pricing /healthz; do printf '%-10s %s\n' "$p" "$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 https://yachtpedigree.com$p)"; done
echo "Log: $LOG"
