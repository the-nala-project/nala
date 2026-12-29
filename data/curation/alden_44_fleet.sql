-- The 21 Alden 44s on the Coast Guard list (curator, Dec 14 2026: "add the aldens").
-- GAMMON is registered at 43.0 ft; her hull number (010) and her sale ad say Alden 44.
-- Chosen one by one: 43.9 to 44.2 ft by 12.5 ft, Tillotson-Pearson (TSP44...) or Alden Yachts (ADN44...). J/44s, 45s and the 12.0 ft boats are not these.
-- DOS has no hull number on the list: in by her size, year and builder. Boats registered to Alden Yachts without a TSP number get no builder link.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Alden 44' AND merged_into IS NULL) cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Tillotson-Pearson' AND merged_into IS NULL) yard;
DO $$ BEGIN IF (SELECT cls IS NULL OR yard IS NULL FROM k) THEN RAISE EXCEPTION 'the class or the yard is missing'; END IF; END $$;
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT v.*, s.source_id AS src, coalesce(nullif(v.hin, ''), nullif(v.hull_number, '')) AS full_hin, NULL::uuid AS hull
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.official_number IN ('589735','603771','615866','621828','619418','625845','629612','621197','621992','632831','654112','663248','664050',
                             '676643','678848','670761','668713','973268','970822','966039','974150')
   AND v.breadth_ft = 12.5 AND v.length_ft BETWEEN 43.0 AND 44.3 AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot);
DO $$ BEGIN IF (SELECT count(*) FROM b) <> 21 THEN RAISE EXCEPTION 'expected 21 Alden 44s, found %', (SELECT count(*) FROM b); END IF; END $$;
UPDATE b SET hull = (SELECT c.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull'
                      WHERE c.attribute = 'official_number' AND c.value_text = b.official_number AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1);
UPDATE b SET hull = gen_random_uuid() WHERE hull IS NULL;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (Alden 44 %s) [USCG %s]', vessel_name, build_year, official_number), 'curator:bj' FROM b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = hull);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(),
       'Coast Guard record, snapshot ' || snapshot
  FROM b, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(full_hin),    '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('loa_ft',      to_jsonb(length_ft),   '(,)'::daterange),
    ('beam_ft',     to_jsonb(breadth_ft),  '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       coalesce('Alden 44, hull ' || full_hin, 'Alden 44 by size, year and builder; no hull number on the list')
  FROM b, k, LATERAL (VALUES (cls, 'instance_of_design'), (CASE WHEN full_hin LIKE 'TSP%' OR builder LIKE 'TILLOTSON%' THEN yard END, 'hull_built_by')) l(t, rel)
 WHERE t IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT e.label, (SELECT count(*) FROM core.claim c WHERE c.entity_id = e.entity_id) facts, (SELECT count(*) FROM core.relationship r WHERE r.from_entity = e.entity_id) links
  FROM b JOIN core.entity e ON e.entity_id = hull ORDER BY build_year, official_number;
COMMIT;
