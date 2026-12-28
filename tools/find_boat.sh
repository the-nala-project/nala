#!/bin/bash
# "Do we have her?" on LIVE, read-only (live opens read-only outside mutate.sh). Changes nothing.
#   tools/find_boat.sh SHAMROCK            by boat name (any part, any case)
#   tools/find_boat.sh SHAMROCK "Shannon"  name, only in classes whose name contains the second word
set -euo pipefail
. "$(dirname "$0")/../infra/envs/live/lib.sh"
[ $# -ge 1 ] || die "usage: tools/find_boat.sh NAME [CLASS]"
psql "$(admin_url nala)" -X -q -P pager=off -v ON_ERROR_STOP=1 -v name="%$1%" -v cls="%${2:-}%" <<'SQL'
SELECT h.entity_id AS hull_id, h.label,
       (SELECT d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' LIMIT 1) AS class,
       (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'year_built' AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1) AS year,
       (SELECT count(*) FROM core.claim c WHERE c.entity_id = h.entity_id AND c.recorded_to IS NULL) AS facts,
       (SELECT string_agg(DISTINCT s.publisher, ', ') FROM core.claim c JOIN bronze.source s ON s.source_id = c.source_id WHERE c.entity_id = h.entity_id AND c.recorded_to IS NULL) AS sources,
       'https://yachtpedigree.com/dossier/' || h.entity_id AS page
  FROM core.entity h
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND (h.label ILIKE :'name' OR EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name' AND c.recorded_to IS NULL AND c.value_text ILIKE :'name'))
   AND EXISTS (SELECT 1 FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND d.label ILIKE :'cls')
 ORDER BY 3, 4 LIMIT 40;
SQL
