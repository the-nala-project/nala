-- AVALON (1993), a one-off Shannon Custom Downeast 36 drawn by Royal Lowell, as her own power class under Shannon Yachts (BJ Dec 31 2026:
-- "a custom one off ... not a Voyager"). Facts from her HMY listing. No owner names, no price on the class (site rule). Adds only. Safe to repeat.
-- She is already on file, in the Shannon 35 (the Coast Guard length put her there): BJ Dec 31 2026 "yes to avalon" = move her record.
-- Her Shannon 35 link is closed (recorded_to, history kept, as the Morris 38 move of Dec 11) and her own class link added. The Shannon 43
-- AVALON (1993) is another boat and is left alone. Stops without a change unless exactly one 1993 AVALON is in the Shannon 35.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) <> 1 THEN RAISE EXCEPTION 'expected one Shannon Yachts'; END IF;
  IF (SELECT count(DISTINCT n.entity_id) FROM core.claim n JOIN core.relationship r ON r.from_entity = n.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
        JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Shannon 35' AND d.entity_type = 'design'
       WHERE n.attribute = 'name' AND n.value_text ILIKE 'avalon' AND n.recorded_to IS NULL) NOT IN (0, 1)
  THEN RAISE EXCEPTION 'more than one AVALON in the Shannon 35: nothing changed, ask BJ'; END IF;
END $$;
-- her record in the Shannon 35, if still there
CREATE TEMP TABLE old ON COMMIT DROP AS
SELECT r.rel_id, r.from_entity AS hull FROM core.relationship r
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Shannon 35' AND d.entity_type = 'design'
  JOIN core.claim n ON n.entity_id = r.from_entity AND n.attribute = 'name' AND n.value_text ILIKE 'avalon' AND n.recorded_to IS NULL
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'HMY-AVALON', 'broker', 'https://www.hmy.com/yachts-for-sale/shannon-custom-downeast-36-1993-avalon-2849410', '1993 Shannon Custom Downeast 36 Avalon', 'HMY Yachts', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.hmy.com/yachts-for-sale/shannon-custom-downeast-36-1993-avalon-2849410');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Royal Lowell'), ('design', 'Shannon Custom Downeast 36')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND lower(e.label) = lower(l) AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) AS y,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND lower(label) = 'royal lowell' AND merged_into IS NULL ORDER BY created_at LIMIT 1) AS rl,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon Custom Downeast 36' AND merged_into IS NULL) AS c,
       coalesce((SELECT hull FROM old LIMIT 1),
                (SELECT r.from_entity FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Shannon Custom Downeast 36'
                  WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL LIMIT 1)) AS h,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.hmy.com/yachts-for-sale/shannon-custom-downeast-36-1993-avalon-2849410') AS s;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, s, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'AVALON, BJ Dec 31 2026', now(), n
  FROM k CROSS JOIN LATERAL (VALUES
    (rl, 'party_name', '"Royal Lowell"'::jsonb, 'designed', NULL::text), (rl, 'party_role', '"naval_architect"', 'designed', NULL),
    (c, 'design_name', '"Shannon Custom Downeast 36"', 'designed', 'A one-off; not the Shannon Voyager 36'), (c, 'brand', '"Shannon"', 'designed', NULL),
    (c, 'vessel_type', '"power"', 'designed', NULL), (c, 'hull_material', '"Fiberglass"', 'designed', NULL),
    (c, 'loa_ft', '36', 'designed', NULL), (c, 'beam_ft', '12.5', 'designed', NULL), (c, 'draft_max_ft', '3', 'designed', NULL),
    (h, 'name', '"AVALON"', 'as_built', NULL), (h, 'year_built', '1993', 'as_built', NULL), (h, 'vessel_type', '"power"', 'as_built', NULL),
    (h, 'hull_material', '"Fiberglass"', 'as_built', 'Awlgrip finish; hull-up refit 2018')) x(e, a, v, b, n)
 WHERE x.e IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim z WHERE z.entity_id = x.e AND z.attribute = x.a AND z.recorded_to IS NULL);
DO $$ BEGIN IF (SELECT h FROM k) IS NULL THEN RAISE EXCEPTION 'AVALON not found in the Shannon 35 or her own class: nothing changed'; END IF; END $$;
UPDATE core.relationship r SET recorded_to = now() FROM old WHERE r.rel_id = old.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM k CROSS JOIN LATERAL (VALUES (rl, c, 'designed', 'Shannon Custom Downeast 36, Royal Lowell'), (c, y, 'built_by', 'Shannon Boat Company, Bristol, RI'),
       (h, c, 'instance_of_design', 'AVALON, the one-off; was on the Shannon 35 by her registered length (BJ Dec 31 2026)'), (h, y, 'hull_built_by', 'Shannon Boat Company, 1993')) x(f, t, rel, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);
SELECT (SELECT label FROM core.entity WHERE entity_id = h) AS avalon, (SELECT count(*) FROM core.claim WHERE entity_id = c) AS class_facts,
       (SELECT count(*) FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Shannon 35' WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL) AS shannon_35_hulls FROM k;
COMMIT;
