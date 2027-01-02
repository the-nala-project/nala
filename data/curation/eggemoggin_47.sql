-- Eggemoggin 47: Brooklin Boat Yard's cold-molded spirit-of-tradition daysailer, first drawn by Robert W. Stephens for LENA (2001);
-- foil, keel and rudder by Jim Taylor (BJ's offer list, Jan 2 2027: "rock on what is open"). Four boats named in the yard's own list:
-- LENA 2001, LARK 2012, IRIS 2013, LYNNETTE 2013. TINK (2022) and HARPER are the later Eggemoggin 47+, a Will Sturdy redesign: in the
-- class note, not loaded as 47s. SPARROW (2013) is left out: she may be one of the 2013 boats renamed. Owners never named. Adds only.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Brooklin Boat Yard' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Brooklin Boat Yard'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Jim Taylor' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Jim Taylor'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('BBY-E47', 'builder', 'https://www.brooklinboatyard.com/eggemoggin-47', 'Eggemoggin 47', 'Brooklin Boat Yard'),
  ('BBY-BOATS', 'builder', 'https://brooklinboatyard.com/bby-boats', 'Our Boats 1960-2024', 'Brooklin Boat Yard'),
  ('NGY-LENA', 'broker', 'https://www.ngyachting.com/sailingyacht-sales/2001-brooklin-boat-yard-eggemoggin-47-lena-brooklin-maine-for-sale/34744/', 'Brooklin Boat Yard Eggemoggin 47 2001 LENA', 'Northrop & Johnson (ngyachting.com)'),
  ('YACHTR-IRIS', 'broker', 'https://yachtr.com/47-brooklin_boat_yard-2013-2810014', '2013 Brooklin Boat Yard 47 IRIS', 'yachtr.com')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = tg);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Eggemoggin 47'), ('party', 'Robert W. Stephens'),
  ('hull', 'LENA (Eggemoggin 47 2001)'), ('hull', 'LARK (Eggemoggin 47 2012)'), ('hull', 'IRIS (Eggemoggin 47 2013)'), ('hull', 'LYNNETTE (Eggemoggin 47 2013)')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Eggemoggin 47' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Brooklin Boat Yard' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Robert W. Stephens' AND merged_into IS NULL) AS rws,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Jim Taylor' AND merged_into IS NULL) AS jt,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'BBY-E47') AS e47,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'BBY-BOATS') AS boats,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'NGY-LENA') AS lena_src,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'YACHTR-IRIS') AS iris_src;
CREATE TEMP TABLE h ON COMMIT DROP AS
SELECT e.entity_id AS hull, z.nm, z.yr, z.s FROM (VALUES
  ('LENA (Eggemoggin 47 2001)', 'LENA', 2001, 'lena'), ('LARK (Eggemoggin 47 2012)', 'LARK', 2012, 'boats'),
  ('IRIS (Eggemoggin 47 2013)', 'IRIS', 2013, 'iris'), ('LYNNETTE (Eggemoggin 47 2013)', 'LYNNETTE', 2013, 'boats')) z(l, nm, yr, s)
  JOIN core.entity e ON e.entity_type = 'hull' AND e.label = z.l AND e.merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', bs, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Eggemoggin 47, Jan 2 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name', '"Eggemoggin 47"'::jsonb, e47, 'designed', 'Brooklin Boat Yard design, first drawn by Robert W. Stephens; foil, keel and rudder by Jim Taylor'),
    (cls, 'brand', '"Brooklin Boat Yard"', e47, 'designed', NULL),
    (cls, 'vessel_type', '"sail"', e47, 'designed', NULL),
    (cls, 'loa_ft', '46.58', lena_src, 'as_built', 'LENA: 46 ft 7 in'),
    (cls, 'lwl_ft', '34.5', lena_src, 'as_built', 'LENA: 34 ft 6 in'),
    (cls, 'beam_ft', '9', lena_src, 'as_built', 'LENA: 9 ft 0 in'),
    (cls, 'draft_max_ft', '7', lena_src, 'as_built', 'LENA: 7 ft 0 in; IRIS (2013) 7 ft 6 in'),
    (cls, 'displacement_lb', '10300', lena_src, 'as_built', 'LENA: 10,300 lb, ballast 5,600 lb; IRIS 10,800 lb'),
    (cls, 'hull_material', '"wood"', e47, 'designed', 'Cold-molded; fin and bulb lead keel, carbon spade rudder')) f(e, a, v, s, bs, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT h.hull, a, v, '(,)'::daterange, CASE h.s WHEN 'lena' THEN b.lena_src WHEN 'iris' THEN b.iris_src ELSE b.boats END, 'text', 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Eggemoggin 47, Jan 2 2027', now(), NULL
  FROM h CROSS JOIN b CROSS JOIN LATERAL (VALUES ('name', to_jsonb(h.nm)), ('year_built', to_jsonb(h.yr)), ('hull_material', '"wood"'::jsonb)) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.hull AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, b.e47, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Eggemoggin 47, Jan 2 2027'
  FROM b CROSS JOIN LATERAL (VALUES (rws, cls, 'designed'), (jt, cls, 'designed'), (cls, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT h.hull, t, rel, b.boats, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Eggemoggin 47, Jan 2 2027'
  FROM h CROSS JOIN b CROSS JOIN LATERAL (VALUES (b.cls, 'instance_of_design'), (b.yard, 'hull_built_by')) z(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = h.hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT (SELECT count(*) FROM h) AS hulls, (SELECT count(*) FROM core.relationship r JOIN h ON r.from_entity = h.hull) AS links;
COMMIT;
