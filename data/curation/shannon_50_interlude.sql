-- INTERLUDE, 1982 Shannon 50 ketch, and the broker's film of her (approved by BJ Dec 13 2026: "Yes, add her").
-- Facts from La Paz Yachts' page, read Dec 13 2026. Not found as a Shannon in the Coast Guard file; no hull number known.
-- Held: beam (16.08 given, looks too wide), draft (6.8, board up or down not said). Her listing is filed as of Dec 13 2026 ($154,000).
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 50' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Shannon 50 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Shannon Yachts'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'LAPAZ-INTERLUDE', 'broker', 'https://www.lapazyachts.com/yachts-for-sale/50-shannon-ketch/', '50'' Shannon Ketch, Interlude', 'La Paz Yachts', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.lapazyachts.com/yachts-for-sale/50-shannon-ketch/');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'INTERLUDE (Shannon 50 1982)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'INTERLUDE (Shannon 50 1982)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'INTERLUDE (Shannon 50 1982)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 50' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.lapazyachts.com/yachts-for-sale/50-shannon-ketch/') AS src;
INSERT INTO core.claim (entity_id, attribute, value, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT hull, a, v, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'INTERLUDE, BJ Dec 13 2026', now()
  FROM b, (VALUES ('name', '"INTERLUDE"'::jsonb), ('year_built', '1982'), ('hull_material', '"Fiberglass"'),
                  ('loa_ft', '50.92'), ('lwl_ft', '42.75'), ('displacement_lb', '39000')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'INTERLUDE, broker''s page and film, BJ Dec 13 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) z(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
-- her listing, as seen Dec 13 2026, so she counts as a known survivor
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'listing', 'Shannon 50 1982 [La Paz Yachts INTERLUDE]', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'listing' AND label = 'Shannon 50 1982 [La Paz Yachts INTERLUDE]' AND merged_into IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT l.entity_id, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'INTERLUDE, BJ Dec 13 2026', now()
  FROM b JOIN core.entity l ON l.entity_type = 'listing' AND l.label = 'Shannon 50 1982 [La Paz Yachts INTERLUDE]' AND l.merged_into IS NULL,
       (VALUES ('ask_price', '{"amount": "154000", "currency": "USD"}'::jsonb, '[2026-12-13,)'::daterange),
               ('listing_status', '"active"', '[2026-12-13,)'),
               ('listing_url', '"https://www.lapazyachts.com/yachts-for-sale/50-shannon-ketch/"', '(,)'),
               ('location', '"La Paz, Baja California Sur, Mexico"', '(,)')) f(a, v, p)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = l.entity_id AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT l.entity_id, hull, 'listing_of', src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'INTERLUDE, broker''s page, BJ Dec 13 2026'
  FROM b JOIN core.entity l ON l.entity_type = 'listing' AND l.label = 'Shannon 50 1982 [La Paz Yachts INTERLUDE]' AND l.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = l.entity_id AND x.rel_type = 'listing_of' AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=Cxho6YxH5-Q', 'La Paz Yachts', 'INTERLUDE, a 1982 Shannon 50 ketch, video tour', DATE '2025-07-03' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=Cxho6YxH5-Q', 'La Paz Yachts', 'INTERLUDE, a 1982 Shannon 50 ketch, video tour',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%Cxho6YxH5-Q%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links,
       (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
