#!/bin/bash
# Dec 27 2026 (BJ: "do 5 6 7 8, skip backup as one was just done"; full backup flashback_2026-12-27_1746 taken before this).
#   1. Little Harbor 58: the migration held since Dec 3 (was 89), now migration 96
#   2. Tartan 34C class (data/curation/tartan34c_2026-12-12.sql, adds only, rerunnable)
#   3. read-only report: Sabre 38 classes and sizes (BJ: one page showing Mark I and Mark II), and which video classes exist
#   infra/envs/live/dec27.sh          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/dec27.sh   -> live (BJ's word, Dec 27 2026)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup after
cd "$ROOT"
export DATABASE_URL; DATABASE_URL=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
Q() { psql "$DATABASE_URL" -X -P pager=off -v ON_ERROR_STOP=1 "$@"; }

say "1. migrations (Little Harbor 58)"
sqlx migrate run --source db/migrations
Q -qAt -c "SELECT 'migration ' || max(version) FROM _sqlx_migrations"
Q -c "SELECT label FROM core.entity WHERE entity_type = 'design' AND label LIKE 'Little Harbor 5%' AND merged_into IS NULL"

say "2. Tartan 34C class"
Q -f data/curation/tartan34c_2026-12-12.sql

say "3. report, read only"
Q -c "SELECT e.entity_id, e.label, c.attribute, c.value_num, c.claim_id
        FROM core.entity e LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.attribute IN ('loa_ft', 'beam_ft')
             AND c.status = 'accepted' AND c.recorded_to IS NULL
       WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label ILIKE '%sabre%38%' ORDER BY 2, 3"
Q -c "SELECT entity_type, label, entity_id FROM core.entity WHERE merged_into IS NULL AND entity_type IN ('design', 'party')
         AND (label ILIKE 'Bristol%' OR label ILIKE 'Alden 44%' OR label ILIKE 'Morris M29%' OR label ILIKE 'Lyman-Morse%'
              OR label = 'Tartan 34C') ORDER BY 1, 2"
Q -c "SELECT url FROM gold.entity_video WHERE url ~ '(wjx5wfPFrpk|akefqZDkgd8|gbk4n5VouLQ|5CJ7wAdE_18|86iePtpAuiA|aAaBB0Xqhbw|MK89IJiAlww|AFxtxsrLWpA|b36WwYgH2Q8|LqQAvV6g9SA|LDfrsBbdDNo|XXQpqRknYXc|v-MosfTCwu8|S2AoP30zt-U|PxmIyoF-TZ8|VW11zjkF5nI|cVN2KErSA0s|_tYJjVxQSZM)'
       UNION ALL SELECT url FROM gold.hull_video WHERE url ~ '(cVN2KErSA0s)'"
say "done"
