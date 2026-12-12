-- BJ Dec 11 2026, Tartan release extras. Rerunnable.
--  * Tartan Marine is still in business (BJ: "Tartan still in biz"): /builders shows it under Still in business.
--  * Tartan 37 class video: BoatFools tour of a 1982 Tartan 37, one owner for 42 years (BJ: "that's provenance").
--    The boat is PUFFIN (BJ Dec 11), USCG 645773: 1982, 37.3 ft, TARTAN MARINE COMPANY, hailing port Pemaquid Harbor ME.
--    The video goes on her boat page too (found by her USCG number: entity ids differ between staging and live).
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at,
                        decision_reason, accepted_at, locator)
SELECT p.entity_id, 'party_status', to_jsonb('active'::text), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 11 2026: Tartan still in business', now(), 'https://www.tartanyachts.com/'
  FROM core.entity p
 WHERE p.entity_type = 'party' AND p.label = 'Tartan Marine' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = 'party_status' AND c.recorded_to IS NULL);

INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT d.entity_id, 'https://www.youtube.com/watch?v=qbUaJLtHo4E', 'BoatFools Sailing',
       'Is This The BEST Sailboat For The Money? Rare One-Owner GEM of a Tartan 37 for $65,000! Full Tour!', 1
  FROM core.entity d WHERE d.entity_type = 'design' AND d.label = 'Tartan 37' AND d.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT c.entity_id, 'https://www.youtube.com/watch?v=qbUaJLtHo4E', 'BoatFools Sailing',
       'Is This The BEST Sailboat For The Money? Rare One-Owner GEM of a Tartan 37 for $65,000! Full Tour!', NULL,
       'USCG 645773: PUFFIN, Tartan Marine 1982, 37.3 ft; one owner for 42 years (video)'
  FROM core.claim c JOIN core.entity h ON h.entity_id = c.entity_id AND h.entity_type = 'hull' AND h.merged_into IS NULL
 WHERE c.attribute = 'official_number' AND c.value_text = '645773' AND c.recorded_to IS NULL
ON CONFLICT (hull_id, url) DO NOTHING;
-- PUFFIN's MMSI from the FCC ship station licence that carries her USCG number (l_ship.zip of 2026-11-29): licence WDQ9246,
-- MMSI 368469510, active, granted 2026-04-24 to 2036-04-24. Proposed, as load_fcc_mmsi.sh does; accept it in curation.
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, locator, note)
SELECT c.entity_id, 'mmsi', to_jsonb('368469510'::text), 'fcc:ship_license', 'agent', 'single_source', 'proposed',
       'FCC ULS ship station licenses (l_ship.zip, 2026-11-29)', 'FCC license WDQ9246 (vessel Puffin, USCG 645773), active to 04/24/2036'
  FROM core.claim c JOIN core.entity h ON h.entity_id = c.entity_id AND h.entity_type = 'hull' AND h.merged_into IS NULL
 WHERE c.attribute = 'official_number' AND c.value_text = '645773' AND c.recorded_to IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim m WHERE m.entity_id = c.entity_id AND m.attribute = 'mmsi' AND m.recorded_to IS NULL);
-- EVENTIDE (BJ Dec 11: "do we have this lovely Morris 38?"): USCG 999782, Morris Yachts 1994, 37.4 x 11.6 ft, Bath ME. Boat video.
-- She sits in the USCG "Morris 37" group; her size matches the Paine Morris 38 (37.42 x 11.58). Class question left to BJ.
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT c.entity_id, 'https://www.youtube.com/watch?v=sOPG6UuKzrQ', 'East Coast Yacht Sales',
       'Morris Yachts 38 SOLD by Ben Knowles from East Coast Yacht Sales', NULL,
       'USCG 999782: EVENTIDE, Morris Yachts 1994, 37.4 ft (BJ: this is her)'
  FROM core.claim c JOIN core.entity h ON h.entity_id = c.entity_id AND h.entity_type = 'hull' AND h.merged_into IS NULL
 WHERE c.attribute = 'official_number' AND c.value_text = '999782' AND c.recorded_to IS NULL
ON CONFLICT (hull_id, url) DO NOTHING;
COMMIT;
