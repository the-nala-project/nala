-- The Nala Project: migration 37 — the Block Island 40, the Bermuda 40's forerunner (BJ Nov 27, 2026: "reference the block island 40 too").
-- Source: Wikipedia "Block Island 40" (CC BY-SA; facts only, cited): designed by William Tripp, Jr. 1956-57, first built 1957
-- (Mark I American Boatbuilding / Beetle Boat; Mark II Metalmast Marine 1974-77; Mark III Migrator Yachts 1985-2000+); also sold
-- as the Vitesse 40; "modified by Tripp for Hinckley Yachts and sold as the Bermuda 40". The original commissioning owner is a
-- private person: not stored.

INSERT INTO bronze.source (kind, tag, url, title, publisher, fetched_at, policy_verdict, rights_note)
SELECT 'press', 'WP-BI40', 'https://en.wikipedia.org/wiki/Block_Island_40', 'Block Island 40 (Wikipedia)', 'Wikipedia', now(),
       'GREEN_LICENSED', 'facts only, cite (CC BY-SA)'
WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'WP-BI40');

INSERT INTO core.entity (entity_type, label)
SELECT 'design', 'Block Island 40'
WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Block Island 40' AND merged_into IS NULL);

-- design facts, curator-verified from the cited article
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, a.attr, to_jsonb(a.val), s.source_id, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'Wikipedia Block Island 40', now(), a.note
  FROM core.entity d
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'WP-BI40' ORDER BY source_id LIMIT 1) s
  CROSS JOIN (VALUES ('design_name', 'Block Island 40', 'also sold as the Vitesse 40; designed 1956-57, first built 1957; Mark I American Boatbuilding (Beetle Boat), Mark II Metalmast Marine 1974-77, Mark III Migrator Yachts 1985-2000+')) AS a(attr, val, note)
 WHERE d.entity_type = 'design' AND d.label = 'Block Island 40' AND d.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- Bill Tripp Jr. designed it; the Bermuda 40 (and its marks) derived from it
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, status)
SELECT f.entity_id, t.entity_id, x.rel, s.source_id, 'curator:bj', 'curator', 'accepted'
  FROM (VALUES ('party', 'Bill Tripp Jr.', 'design', 'Block Island 40', 'designed'),
               ('design', 'Hinckley Bermuda 40', 'design', 'Block Island 40', 'derived_from'),
               ('design', 'Hinckley Bermuda 40 MKII', 'design', 'Block Island 40', 'derived_from'),
               ('design', 'Hinckley Bermuda 40 MKIII', 'design', 'Block Island 40', 'derived_from')) AS x(ft, fl, tt, tl, rel)
  JOIN core.entity f ON f.entity_type = x.ft AND f.label = x.fl AND f.merged_into IS NULL
  JOIN core.entity t ON t.entity_type = x.tt AND t.label = x.tl AND t.merged_into IS NULL
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'WP-BI40' ORDER BY source_id LIMIT 1) s
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = f.entity_id AND r.to_entity = t.entity_id
                     AND r.rel_type = x.rel AND r.recorded_to IS NULL);
