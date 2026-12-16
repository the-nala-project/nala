-- SPIRIT II, 1980 Tartan 37, hull 238, and the Lady K film on the Tartan 37 centerboard (BJ sent both Dec 15 2026).
-- STAGED: needs BJ's word, then mutate.sh. Her own film is already on the class page; this puts it on her too. No owner named.
-- The broker's page says sold. The hull number is as printed in the broker's listing, one digit short (M0E, probably M80E).
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan 37' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Tartan 37 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Tartan Marine' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'YACHTR-SPIRIT-II', 'broker', 'https://yachtr.com/37-tartan-1980-2856108/', '1980 Tartan 37, SPIRIT II', 'David Walters Yachts', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://yachtr.com/37-tartan-1980-2856108/');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'SPIRIT II (Tartan 37 1980)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'SPIRIT II (Tartan 37 1980)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'SPIRIT II (Tartan 37 1980)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan 37' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Tartan Marine' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachtr.com/37-tartan-1980-2856108/') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT hull, a, v, '(,)'::daterange, page, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SPIRIT II, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    ('name', '"SPIRIT II"'::jsonb, NULL::text),
    ('year_built', '1980'::jsonb, NULL),
    ('hull_no', '"TAR37238M0E"'::jsonb, 'As printed in the broker''s listing; one digit short'),
    ('loa_ft', '37.33'::jsonb, '37 ft 4 in'),
    ('beam_ft', '11.92'::jsonb, '11 ft 11 in'),
    ('draft_max_ft', '7.75'::jsonb, '7 ft 9 in, centerboard down'),
    ('draft_min_ft', '4.17'::jsonb, '4 ft 2 in, centerboard up'),
    ('displacement_lb', '15500'::jsonb, NULL)) f(a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, page, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SPIRIT II, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) z(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=RolkNomfZsw', 'David Walters Yachts', 'SPIRIT II, a 1980 Tartan 37', DATE '2026-08-01' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=GMoIfijjuto', 'Lady K Sailing', 'How the Tartan 37''s centerboard works, and whether you want one', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%GMoIfijjuto%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
