-- The Nala Project: migration 85 — motor sailor builders (BJ Dec 2 2026): Little Harbor (on file), Nordhavn (Pacific Asian Enterprises),
-- Nauticat (Siltala Yachts until 2005) and Gulfstar, with the classes a source supports: two engines, or a source that calls her a
-- motor sailer. The model list is Claude's, for BJ to check (decided_by migration:85). Undo a class: retire its vessel_type claim.
-- Little Harbor 75 is on one broker's listing; her page needs a browser, its figures were read from the search extract.

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', p, 'migration:85' FROM unnest(ARRAY['Nordhavn', 'Nauticat Yachts', 'Gulfstar Yachts', 'Jeff Leishman', 'Wilho Aarnipalo', 'Vince Lazzara', 'Richard C. Lazzara']) p
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = p AND merged_into IS NULL);

CREATE TEMP TABLE ms (label text, brand text, builder text, designer text, url text, title text, publisher text, kind text, facts jsonb) ON COMMIT DROP;
INSERT INTO ms VALUES
 ('Little Harbor 75', 'Little Harbor', 'Little Harbor', 'Ted Hood Design Group', 'https://shestakovyachtsales.com/en/yachts-for-sale/boat/little_harbor/75/wind_wizard/1982/259735', 'Wind Wizard, 1982 Little Harbor 75 (Shestakov listing)', 'Shestakov Yacht Sales', 'broker',
  '{"loa_ft": 75, "beam_ft": 18, "draft_min_ft": 6.5, "displacement_lb": 127000, "fuel_gal": 750, "water_gal": 575, "engine_count": 2, "engine_make": "Perkins", "engine_model": "6-354", "engine_fuel": "diesel", "motorsailer_basis": "two engines, and her listing files her under motorsailor (Wind Wizard, 1982); other Little Harbor 75s are listed as cruising or racing sailboats; figures are from the one listing"}'),
 ('Nordhavn 56 MS', 'Nordhavn', 'Nordhavn', 'Jeff Leishman', 'https://sailingmagazine.net/article-permalink-838.html', 'Nordhavn 56MS', 'Sailing Magazine', 'press',
  '{"loa_ft": 57.42, "lwl_ft": 52.5, "beam_ft": 16.58, "draft_max_ft": 7.0, "displacement_lb": 95000, "ballast_lb": 17500, "sail_area_sqft": 1147, "engine_count": 1, "engine_make": "Lugger", "engine_model": "L1066T", "engine_hp": 165, "engine_fuel": "diesel", "fuel_gal": 800, "water_gal": 250, "hull_material": "Fiberglass", "motorsailer_basis": "one engine; her builder calls her a motorsailer"}'),
 ('Nauticat 33', 'Nauticat', 'Nauticat Yachts', 'Wilho Aarnipalo', 'https://www.boat-specs.com/sailing/sailboats/siltala-yachts/nauticat-33', 'Nauticat 33 specifications', 'Boat-Specs.com', 'press',
  '{"design_year": 1967, "hulls_built": 1500, "loa_ft": 33.14, "lwl_ft": 28.22, "beam_ft": 10.66, "draft_max_ft": 4.1, "displacement_lb": 16535, "ballast_lb": 4079, "sail_area_sqft": 517, "rig": "ketch", "engine_count": 1, "engine_hp": 80, "engine_fuel": "diesel", "fuel_gal": 158.5, "water_gal": 66, "hull_material": "Fiberglass", "motorsailer_basis": "one engine; Yachting Monthly calls her a motorsailer (about 1,500 built, by her source; other counts differ)"}'),
 ('Nauticat 44', 'Nauticat', 'Nauticat Yachts', NULL, 'https://en.wikipedia.org/wiki/Nauticat', 'Nauticat (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source calls her an ocean-going motorsailer; engine not stated"}'),
 ('Gulfstar 53 MS', 'Gulfstar', 'Gulfstar Yachts', 'Vince Lazzara', 'https://goodoldboat.com/saildata/boat/gulfstar-53-ketch/', 'Gulfstar 53 Ketch', 'Good Old Boat', 'press',
  '{"design_year": 1971, "hulls_built": 27, "loa_ft": 53.0, "beam_ft": 15.3, "rig": "ketch", "engine_fuel": "diesel", "hull_material": "Fiberglass", "motorsailer_basis": "her source calls her a motorsailer; engine count not stated"}'),
 ('Gulfstar 36 MS', 'Gulfstar', 'Gulfstar Yachts', 'Vince Lazzara', 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a motorsailor; engine not stated"}'),
 ('Gulfstar 61 MS', 'Gulfstar', 'Gulfstar Yachts', NULL, 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a motorsailor; engine not stated"}'),
 ('Gulfstar 39 Sailmaster', 'Gulfstar', 'Gulfstar Yachts', 'Richard C. Lazzara', 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a performance motorsailor; engine not stated", "design_year": 1981, "hulls_built": 60}'),
 ('Gulfstar 40 Sailmaster', 'Gulfstar', 'Gulfstar Yachts', 'Richard C. Lazzara', 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a center-cockpit performance motorsailor; engine not stated", "design_year": 1981, "hulls_built": 12}'),
 ('Gulfstar 47 Sailmaster', 'Gulfstar', 'Gulfstar Yachts', 'Vince Lazzara', 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a sailmaster motorsailor; engine not stated"}'),
 ('Gulfstar 50 Sailmaster', 'Gulfstar', 'Gulfstar Yachts', 'Vince Lazzara', 'https://en.wikipedia.org/wiki/Gulfstar_Yachts', 'Gulfstar Yachts (Wikipedia)', 'Wikipedia', 'press',
  '{"motorsailer_basis": "her source lists her as a performance motorsailor; engine not stated"}');

INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'MS85-' || row_number() OVER (ORDER BY url), kind, url, title, publisher, CASE WHEN publisher = 'Wikipedia' THEN 'GREEN_LICENSED' ELSE 'YELLOW_OK' END, now()
  FROM (SELECT DISTINCT url, title, publisher, kind FROM (SELECT url, title, publisher, kind FROM ms UNION ALL
        SELECT 'https://jmys.com/listings/nordhavn-56-nordsail-one', 'Nordhavn 56 Motorsailer NordSail One (JMYS listing)', 'JMYS', 'broker') u) ms
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = ms.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', label, 'migration:85' FROM ms
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label = ms.label);

CREATE TEMP TABLE ms_id ON COMMIT DROP AS
SELECT m.*, e.entity_id AS did, (SELECT source_id FROM bronze.source b WHERE b.url = m.url ORDER BY 1 LIMIT 1) AS src
  FROM ms m JOIN core.entity e ON e.entity_type = 'design' AND e.merged_into IS NULL AND e.label = m.label;

-- no longer "modern": the 1999 rule does not apply to motor sailers
UPDATE core.claim SET recorded_to = now()
 WHERE attribute = 'design_era' AND value_text = 'modern' AND recorded_to IS NULL AND entity_id IN (SELECT did FROM ms_id);
-- a vessel_type already on file gives way
UPDATE core.claim SET recorded_to = now()
 WHERE attribute = 'vessel_type' AND value_text <> 'motorsailer' AND recorded_to IS NULL AND entity_id IN (SELECT did FROM ms_id);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT i.did, f.key, f.value, CASE WHEN i.kind = 'broker' THEN 'broker_claimed' ELSE 'designed' END, 'migration:85', 'curator',
       CASE WHEN i.kind = 'broker' THEN 'broker_claimed' ELSE 'single_source' END, 'accepted',
       'migration:85', now(), 'Motor sailor builders (BJ Dec 2 2026); model list for BJ to check', now(), i.src
  FROM ms_id i CROSS JOIN LATERAL jsonb_each(i.facts || jsonb_build_object('design_name', i.label, 'brand', i.brand,
         'vessel_type', 'motorsailer')) f
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = i.did AND c.attribute = f.key AND c.recorded_to IS NULL AND c.status = 'accepted');

INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status,
                               decided_by, decided_at, source_id)
SELECT r.f, r.t, r.rel, '(,)', 'migration:85', 'curator', 'single_source', 'accepted', 'migration:85', now(), r.src
  FROM (SELECT i.did AS f, b.entity_id AS t, 'built_by' AS rel, i.src FROM ms_id i
          JOIN core.entity b ON b.entity_type = 'party' AND b.label = i.builder AND b.merged_into IS NULL
        UNION ALL
        SELECT d.entity_id, i.did, 'designed', CASE WHEN i.label = 'Nordhavn 56 MS'
               THEN (SELECT source_id FROM bronze.source WHERE url = 'https://jmys.com/listings/nordhavn-56-nordsail-one' ORDER BY 1 LIMIT 1) ELSE i.src END FROM ms_id i
          JOIN core.entity d ON d.entity_type = 'party' AND d.merged_into IS NULL AND d.label = i.designer) r
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = r.f AND x.to_entity = r.t AND x.rel_type = r.rel
                     AND x.recorded_to IS NULL AND x.status <> 'rejected');
