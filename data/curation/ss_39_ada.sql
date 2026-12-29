-- S&S 39, the class, with ADA (1982, Prestige Yachts, Perth) and the broker's film of her (BJ sent it and said "Yes, build it" Dec 14 2026).
-- Class figures are a broker's, from the listing of a sister built by the same yard. Design number left out: sources unsure (2062 or 2069).
-- Not in the Coast Guard file. No owner named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_id = '061a8577-236a-4b1f-aadc-e08c237e24fe' AND entity_type = 'party' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Sparkman & Stephens not found'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('EZIYACHT-ADA', 'https://www.youtube.com/watch?v=ypLuT1ZmSDo', 'Sparkman & Stephens 39', 'EZIYACHT'),
  ('YACHTHUB-SS39', 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/sparkman-stephens-s-s39-built-by-prestige-yachts-bayswater-wa/286661', 'Sparkman & Stephens S&S39 Built by Prestige Yachts, Bayswater WA', 'Yachthub')) z(tg, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'S&S 39'), ('party', 'Prestige Yachts'), ('hull', 'ADA (S&S 39 1982)'), ('listing', 'S&S 39 1982 [EZIYACHT ADA]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'ADA (S&S 39 1982)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'S&S 39 1982 [EZIYACHT ADA]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'S&S 39' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Prestige Yachts' AND merged_into IS NULL) AS yard,
       '061a8577-236a-4b1f-aadc-e08c237e24fe'::uuid AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=ypLuT1ZmSDo') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/sparkman-stephens-s-s39-built-by-prestige-yachts-bayswater-wa/286661') AS hub;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'S&S 39 and ADA, BJ Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',     '"S&S 39"'::jsonb, '(,)'::daterange, film, NULL::text),
    (cls, 'brand',           '"S&S"', '(,)', film, 'Built by Prestige Yachts, Perth; the yard called her the Superstar 39'),
    (cls, 'vessel_type',     '"sail"', '(,)', film, NULL),
    (cls, 'loa_ft',          '39.37', '(,)', hub, '12.00 m'),
    (cls, 'beam_ft',         '12.14', '(,)', hub, '3.7 m'),
    (cls, 'draft_max_ft',    '7.55', '(,)', hub, '2.3 m; one boat''s listing'),
    (cls, 'displacement_lb', '17600', '(,)', hub, 'About 8 tonnes, says the broker'),
    (hull, 'name',       '"ADA"', '(,)', film, NULL),
    (hull, 'year_built', '1982', '(,)', film, 'Broker: 1982, built in Perth by Prestige Yachts'),
    (listing, 'listing_status', '"active"', '[2021-02-03,2021-02-04)', film, 'For sale when the film was posted'),
    (listing, 'listing_url',  '"https://www.youtube.com/watch?v=ypLuT1ZmSDo"', '(,)', film, NULL)) f(e, a, v, p, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'S&S 39 and ADA, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by'), (ss, cls, 'designed'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=ypLuT1ZmSDo', 'EZIYACHT', 'ADA, a 1982 S&S 39', DATE '2021-02-03' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=ypLuT1ZmSDo', 'EZIYACHT', 'ADA, a 1982 S&S 39', 1 FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%ypLuT1ZmSDo%');
SELECT cls, hull, (SELECT count(*) FROM core.claim WHERE entity_id = cls) AS class_facts, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts FROM b;
COMMIT;
