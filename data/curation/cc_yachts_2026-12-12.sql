-- BJ Dec 12 2026: "C&C builder page with baltic 39". One record, C&C Yachts, as builder and as designer; linked as DESIGNER of the Baltic 39.
-- Baltic built the 39, so no built_by link to C&C. No status claim: the C&C name has changed hands many times and today's holder is not checked.
-- Source: George H. Cuthbertson Archives, https://www.ghcarchives.com/the-yachts/baltic-39 (C&C job 77-6, Steve Killing; builder OY Baltic Yachts; 74 built)
-- Also sourced there, linked below: Baltic 37 (C&C job 77-19, Steve Killing and Rob Ball).
-- NOT linked: Baltic 42. C&C's 42 was built 1976-1980; all eight of ours are 1982-1985, so they look like the later 42 DP (Doug Peterson). Pending.
-- Adds only; nothing changed or removed. Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'C&C Yachts', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'C&C Yachts' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'party'  AND label = 'C&C Yachts')::uuid cc,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Baltic 39')::uuid b39,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Baltic 37')::uuid b37
  FROM core.entity WHERE merged_into IS NULL;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM k WHERE num_nulls(cc, b39, b37) > 0) THEN RAISE EXCEPTION 'C&C or a Baltic class is missing'; END IF;
END $$;
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT cc, a, to_jsonb(v), 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), n
  FROM k, (VALUES ('party_role', 'builder',         'BJ Dec 12 2026; https://www.ghcarchives.com/c-and-c-resources/c-and-c-yachts-chronology'),
                  ('party_role', 'naval_architect', 'BJ Dec 12 2026; https://www.ghcarchives.com/the-yachts/baltic-39'),
                  ('location',   'Ontario, Canada', 'https://www.ghcarchives.com/c-and-c-resources/c-and-c-yachts-chronology')) z(a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = cc AND c.attribute = a AND c.value = to_jsonb(v) AND c.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT cc, d, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), n
  FROM (SELECT cc, b39 d, 'C&C job 77-6, 1977; https://www.ghcarchives.com/the-yachts/baltic-39' n FROM k
        UNION ALL SELECT cc, b37, 'C&C job 77-19, 1977; https://www.ghcarchives.com/the-yachts/baltic-37' FROM k) z
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = cc AND x.to_entity = d AND x.rel_type = 'designed' AND x.recorded_to IS NULL);
SELECT p.label, r.rel_type, d.label FROM core.relationship r JOIN core.entity p ON p.entity_id = r.from_entity JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE p.label = 'C&C Yachts' AND r.recorded_to IS NULL;
COMMIT;
