-- Swan 43 hull #12, S&S design, 1969, for sale in Phuket, Thailand (BJ Dec 31 2026: "hull #12 do we have her she is for sail in Thailand").
-- Not on file before: the only Swan 43 we held was FREYA (1969, North American listing, $59,000).
-- Facts: the owner's own post and reply in a Facebook group, Dec 2026. Her name, SWAN II, is from the Bay Regatta 2025 results (Sea Yachting, via thailandmarineguide.com: Monohull Cruising and Corinthian classes),
-- "Swan II (a Swan 43 - 1969)", which matches the owner's "Winner of Bay regatta 2025". The owner is not named anywhere on the site (no owner names).
-- Refit years as posted: 2024, 2025, and a block posted as "2006" that sits above 2025 in the list. Filed as 2026: BJ to confirm.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Swan 43' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Swan 43 class: nothing done'; END IF;
  IF EXISTS (SELECT 1 FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id AND c.attribute = 'hull_no' AND c.recorded_to IS NULL
               JOIN core.relationship r ON r.from_entity = e.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
               JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Swan 43'
              WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND c.value_text IN ('12', '012')
                AND e.label <> 'SWAN II (Swan 43 1969)')
  THEN RAISE EXCEPTION 'a Swan 43 hull no. 12 is already on file under another name: nothing done'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'FB-SWAN43-12', 'owner', 'https://www.facebook.com/groups/449091763605890/posts/1706696231178764/',
       'S&S Swan 43 #012, Phuket: refit list and asking price (owner''s post and reply)', 'Facebook group post', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.facebook.com/groups/449091763605890/posts/1706696231178764/');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'SWAN II (Swan 43 1969)'), ('listing', 'Swan 43 1969 [owner, Phuket, SWAN II]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'SWAN II (Swan 43 1969)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Swan 43 1969 [owner, Phuket, SWAN II]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Swan 43' AND merged_into IS NULL) AS cls,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.facebook.com/groups/449091763605890/posts/1706696231178764/') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan 43 #12, owner''s post, BJ Dec 31 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name',         '"SWAN II"'::jsonb, '(,)'::daterange, 'Bay Regatta 2025 results: Swan II (a Swan 43 - 1969), class winner'),
    (hull, 'hull_no',      '"12"'::jsonb, '(,)'::daterange, 'Posted as "S&S Swan 43/012"'),
    (hull, 'year_built',   '1969',  '(,)', NULL),
    (hull, 'rig',          '"sloop"', '(,)', 'Masthead sloop, single spreaders, as the Swan 43 was built (BJ from her photos, Dec 31 2026)'),
    (hull, 'home_port',    '"Phuket, Thailand"', '[2026-12-31,)', 'Registered and based in Phuket'),
    (hull, 'flag_state',   '"TH"',  '[2026-12-31,)', 'Registered in Phuket'),
    (hull, 'restoration_level', '"original_maintained"', '[2026-12-31,)', 'Bought about 2023 from an owner of more than 50 years; on the hard for months in 2026 for the refit after the Bay Regatta. Current IRC rating 0.93; won the Bay Regatta 2025'),
    (listing, 'listing_status', '"active"', '[2026-12-31,2027-01-01)', 'For sale on the date of the post'),
    (listing, 'ask_price', '{"amount": 150000, "currency": "USD"}', '[2026-12-31,2027-01-01)', 'US$150k, owner''s asking price'),
    (listing, 'location',  '"Phuket, Thailand"', '[2026-12-31,2027-01-01)', NULL),
    (listing, 'listing_url', '"https://www.facebook.com/groups/449091763605890/posts/1706696231178764/"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
-- the refits, one per system and year (system_refresh is multi-valued)
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT hull, 'system_refresh', jsonb_build_object('system', s, 'year', y, 'basis', 'stated', 'detail', d, 'mention', m), '[2026-12-31,2026-12-31]'::daterange,
       src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan 43 #12, owner''s post, BJ Dec 31 2026', now()
  FROM b CROSS JOIN LATERAL (VALUES
    ('hull',        2026, 'Deck recaulked, painted, varnished', 'Deck recaulking, painting, varnish'),
    ('propulsion',  2026, 'Engine overhauled; new shaft tube and seal', 'Engine overhaul, new shaft tube and seal'),
    ('electrical',  2026, 'New batteries and charger', 'New batteries, charger'),
    ('rig',         2025, 'Two new spinnakers', 'New spinnakers (2)'),
    ('electrical',  2025, 'New electrical circuit', 'New electric circuit'),
    ('hull',        2025, 'New windlass', 'New windlass'),
    ('electronics', 2024, 'New electronics', 'New electronics'),
    ('propulsion',  2024, 'Added a 120 L fuel tank', 'Add fuel tank (120L)'),
    ('comfort',     2024, 'New cushions', 'New cushions')) f(s, y, d, m)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = 'system_refresh' AND x.recorded_to IS NULL
                     AND x.value->>'system' = s AND (x.value->>'year')::int = y AND x.value->>'mention' = m);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan 43 #12, owner''s post, BJ Dec 31 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT (SELECT count(*) FROM core.claim WHERE entity_id = hull AND recorded_to IS NULL) AS hull_facts,
       (SELECT count(*) FROM core.claim WHERE entity_id = listing AND recorded_to IS NULL) AS listing_facts,
       (SELECT count(*) FROM core.relationship r WHERE r.to_entity = cls AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL) AS swan_43_hulls FROM b;
COMMIT;
