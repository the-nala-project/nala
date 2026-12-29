-- BJ Dec 29 2026 ("3 4 5 7 8"): Dieter Empacher on /designers, the New York 40 (our "Palmer Johnson 40") with Doug Peterson,
-- the Spirit 42 gaff yawl of 2013, the Brewer 12.8 and Brewer 44 as classes of their own with their Fort Myers boats, and KAIROS (Swan 57, hull 43) with her refit yard.
-- Doug Peterson had a write-up on /designers but no record: made here (Dec 29 run 1 stopped on it, nothing written).
-- Adds only; rerunnable. Stops before writing anything if a class or party it builds on is missing or doubled.
\set ON_ERROR_STOP on
BEGIN;

DO $$ DECLARE bad text; BEGIN
  SELECT string_agg(x.t || ' ' || x.l, '; ') INTO bad FROM (VALUES
    ('design', 'Palmer Johnson 40'), ('design', 'Bristol 41.1'), ('design', 'Bristol 43.3'), ('design', 'Bristol 45.5'), ('design', 'Kanter 53'),
    ('design', 'Nautor Swan 57'), ('party', 'Ted Brewer'), ('party', 'Fort Myers Yacht & Shipbuilding'),
    ('party', 'Nautor''s Swan')) x(t, l)
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = x.t AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;

CREATE TEMP TABLE s (tag text, kind text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('SBD-EMPACHER', 'class_data', 'https://sailboatdata.com/designer/empacher-dieter', 'Dieter Empacher', 'SailboatData'),
  ('GOB-NY40', 'press', 'https://goodoldboat.com/saildata/boat/new-york-40/', 'New York 40', 'Good Old Boat'),
  ('SBD-NY40', 'class_data', 'https://sailboatdata.com/builder/palmer-johnson-usa', 'Palmer Johnson (USA)', 'SailboatData'),
  ('PS-BREWER', 'press', 'https://www.practical-sailor.com/sailboat-reviews/brewer-12-8-44/', 'Brewer 12.8/44 Used Boat Review', 'Practical Sailor'),
  ('GOB-BREWER44', 'press', 'https://goodoldboat.com/saildata/boat/brewer-44/', 'Brewer 44', 'Good Old Boat'),
  ('YT-KAIROS', 'video', 'https://www.youtube.com/watch?v=V0PYMY-Ie_k', 'Refit of SY Kairos, a 1982 Swan 57 designed by Sparkman & Stephens', 'SY Kairos');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Dieter Empacher'), ('party', 'Yachtwerft Glückstadt'), ('party', 'Doug Peterson'),
                                       ('design', 'Brewer 12.8'), ('design', 'Brewer 44')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Dieter Empacher' AND merged_into IS NULL) AS de,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Yachtwerft Glückstadt' AND merged_into IS NULL) AS yg,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Doug Peterson' AND merged_into IS NULL) AS dp,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Ted Brewer' AND merged_into IS NULL) AS tb,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Fort Myers Yacht & Shipbuilding' AND merged_into IS NULL) AS fm,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS ns,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Palmer Johnson 40' AND merged_into IS NULL) AS ny,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Brewer 12.8' AND merged_into IS NULL) AS b128,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Brewer 44' AND merged_into IS NULL) AS b44,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 57' AND merged_into IS NULL) AS s57,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://sailboatdata.com/designer/empacher-dieter') AS s_de,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://goodoldboat.com/saildata/boat/new-york-40/') AS s_ny,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://sailboatdata.com/builder/palmer-johnson-usa') AS s_ny2,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.practical-sailor.com/sailboat-reviews/brewer-12-8-44/') AS s_ps,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://goodoldboat.com/saildata/boat/brewer-44/') AS s_44,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=V0PYMY-Ie_k') AS s_yt;

-- 1. facts: Empacher and the Glückstadt yard (parties); the New York 40, Brewer 12.8 and Brewer 44 (classes)
CREATE TEMP TABLE f (e uuid, a text, v jsonb, src bigint, why text) ON COMMIT DROP;
INSERT INTO f SELECT e, a, v, src, why FROM k CROSS JOIN LATERAL (VALUES
  (de, 'party_name', '"Dieter Empacher"'::jsonb, s_de, 'Dieter Empacher, BJ Dec 29 2026'),
  (de, 'party_role', '"naval_architect"', s_de, 'Dieter Empacher, BJ Dec 29 2026'),
  (de, 'location', '"Marblehead, Massachusetts"', s_de, 'Dieter Empacher, BJ Dec 29 2026'),
  (yg, 'party_name', '"Yachtwerft Glückstadt"', s_yt, 'KAIROS refit yard, BJ Dec 29 2026'),
  (yg, 'party_role', '"refit_yard"', s_yt, 'KAIROS refit yard, BJ Dec 29 2026'),
  (yg, 'location', '"Glückstadt, Germany"', s_yt, 'KAIROS refit yard, BJ Dec 29 2026'),
  (dp, 'party_name', '"Doug Peterson"', s_ny, 'Doug Peterson, designer of the New York 40, BJ Dec 29 2026'),
  (dp, 'party_role', '"naval_architect"', s_ny, 'Doug Peterson, designer of the New York 40, BJ Dec 29 2026'),
  (ny, 'design_year', '1977', s_ny2, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'loa_ft', '39.5', s_ny, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'lwl_ft', '32.5', s_ny, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'beam_ft', '12.67', s_ny, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'displacement_lb', '18000', s_ny, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'ballast_lb', '8000', s_ny, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'rig', '"masthead sloop"', s_ny2, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'keel_type', '"Fin keel, spade rudder"', s_ny2, 'New York 40, published figures, BJ Dec 29 2026'),
  (ny, 'hull_material', '"Fiberglass"', s_ny2, 'New York 40, published figures, BJ Dec 29 2026'),
  (b128, 'design_name', '"Brewer 12.8"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'brand', '"Brewer"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'vessel_type', '"sail"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'hull_material', '"Fiberglass"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'design_year', '1983', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'loa_ft', '42', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'beam_ft', '13.5', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'rig', '"cutter"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b128, 'keel_type', '"Shoal keel with centerboard, skeg rudder"', s_ps, 'Brewer 12.8, BJ Dec 29 2026'),
  (b44, 'design_name', '"Brewer 44"', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'brand', '"Brewer"', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'vessel_type', '"sail"', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'hull_material', '"Fiberglass"', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'design_year', '1984', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'loa_ft', '44', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'lwl_ft', '35', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'beam_ft', '13.5', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'displacement_lb', '29000', s_44, 'Brewer 44, BJ Dec 29 2026'),
  (b44, 'rig', '"cutter"', s_ps, 'Brewer 44, BJ Dec 29 2026')) x(e, a, v, src, why);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, CASE WHEN a LIKE 'party%' OR a = 'location' THEN NULL ELSE 'designed' END,
       'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), why, now()
  FROM f WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = f.e AND x.attribute = f.a AND x.recorded_to IS NULL);

-- 2. who drew and built them. Empacher comes after Ted Hood's office on the Bristols he drew there (co-designer); the Kanter 53 is his own.
CREATE TEMP TABLE r (fr uuid, t uuid, rel text, src bigint, note text) ON COMMIT DROP;
INSERT INTO r SELECT k.de, e.entity_id, 'designed', k.s_de,
       CASE WHEN e.label = 'Kanter 53' THEN 'Dieter Empacher design (SailboatData)' ELSE 'co-designer: Dieter Empacher, in Ted Hood''s office (SailboatData)' END
  FROM k JOIN core.entity e ON e.entity_type = 'design' AND e.merged_into IS NULL AND e.label IN ('Bristol 41.1', 'Bristol 43.3', 'Bristol 45.5', 'Kanter 53');
INSERT INTO r SELECT x.* FROM k CROSS JOIN LATERAL (VALUES
  (dp, ny, 'designed', s_ny, 'New York 40, Doug Peterson design for New York Yacht Club members, 1977'),
  (tb, b128, 'designed', s_ps, 'Brewer 12.8, Ted Brewer''s development of his Whitby 42'),
  (b128, fm, 'built_by', s_ps, 'Brewer 12.8, built at Fort Myers'),
  (tb, b44, 'designed', s_44, 'Brewer 44, Ted Brewer''s stretch of the 12.8'),
  (b44, fm, 'built_by', s_44, 'Brewer 44, built at Fort Myers')) x(fr, t, rel, src, note);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT fr, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), note
  FROM r WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = r.fr AND x.to_entity = r.t AND x.rel_type = r.rel AND x.recorded_to IS NULL);

-- 3. the Brewer boats in the Coast Guard file, by Fort Myers hull number: FMW42 234 and up is a 12.8, FMW44 (also typed MFW44) a 44.
--    A boat already on file under any class is left where it is.
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, CASE WHEN v.h ~ '^(FMW|MFW)44' THEN k.b44 ELSE k.b128 END AS c,
       CASE WHEN v.h ~ '^(FMW|MFW)44' THEN 'Brewer 44' ELSE 'Brewer 12.8' END AS cl, k.fm, v.*, n.source_id AS usrc,
       'Fort Myers hull number in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM k, (SELECT u.*, trim(regexp_replace(u.vessel_name, '\s*\*\s*$', '')) AS boat, upper(coalesce(nullif(u.hin, ''), u.hull_number, '')) AS h
             FROM bronze.uscg_vessel u) v
  JOIN bronze.uscg_snapshot n ON n.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND (v.h ~ '^(FMW|MFW)44' OR v.h ~ '^FMW42(23[4-9]|2[4-9][0-9])')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', boat || ' (' || cl || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(boat), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(h), '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) x(a, v, p)
 WHERE v IS NOT NULL AND v <> 'null'::jsonb;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (fm, 'hull_built_by')) l(t, rel);

-- 4. KAIROS, 1982 Swan 57, hull 43 of 49 (the owner's film): her own record, her builder, her 2021 refit at Glückstadt, her film
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'KAIROS (Nautor Swan 57 1982) [hull 43]', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'hull' AND e.label = 'KAIROS (Nautor Swan 57 1982) [hull 43]' AND e.merged_into IS NULL);
CREATE TEMP TABLE kh ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'KAIROS (Nautor Swan 57 1982) [hull 43]' AND merged_into IS NULL) AS h;
INSERT INTO core.claim (entity_id, attribute, value, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT kh.h, a, v, k.s_yt, 'video', 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'the owner''s refit film, BJ Dec 29 2026', now()
  FROM kh, k, (VALUES ('name', '"KAIROS"'::jsonb), ('year_built', '1982'), ('hull_no', '"43"'),
                      ('former_name', '"Serena B."'), ('former_name', '"Noonmark V"'), ('former_name', '"Rampage"')) x(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = kh.h AND c.attribute = x.a AND c.value = x.v AND c.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT kh.h, t, rel, k.s_yt, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), note
  FROM kh, k, LATERAL (VALUES (k.s57, 'instance_of_design', 'KAIROS, Swan 57 hull 43 of 49'), (k.ns, 'hull_built_by', 'Nautor, Finland, 1982'),
                              (k.yg, 'refit_by', '2021: major deck and hull refit (the owner''s time-lapse film)')) x(t, rel, note)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = kh.h AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT kh.h, 'https://www.youtube.com/watch?v=V0PYMY-Ie_k', 'SY Kairos', 'Refit of SY Kairos, a 1982 Swan 57 designed by Sparkman & Stephens', 'BJ Dec 29 2026'
  FROM kh ON CONFLICT (hull_id, url) DO NOTHING;

-- 5. the Spirit 42 gaff yawl of 2013 (Wooden Ships listing, ref 31270, sold): class Spirit 42 (Sean McMillan, Spirit Yachts) and the boat.
--    Her name is not in the listing, so the record carries the broker's reference until it is known.
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'WS-SPIRIT42', 'broker', 'https://woodenships.co.uk/sailing-yacht/spirit-yachts-42-gaff-yawl/', 'Spirit Yachts 42'' Gaff Yawl', 'Wooden Ships', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://woodenships.co.uk/sailing-yacht/spirit-yachts-42-gaff-yawl/');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Spirit 42'), ('hull', 'Spirit 42 gaff yawl (2013) [Wooden Ships ref 31270]')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE s42 ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Spirit 42' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'Spirit 42 gaff yawl (2013) [Wooden Ships ref 31270]' AND merged_into IS NULL) AS h,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Spirit Yachts' AND merged_into IS NULL) AS sy,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sean McMillan' AND merged_into IS NULL) AS sm,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://woodenships.co.uk/sailing-yacht/spirit-yachts-42-gaff-yawl/') AS src;
DO $$ BEGIN IF (SELECT sy IS NULL OR sm IS NULL FROM s42) THEN RAISE EXCEPTION 'Spirit Yachts or Sean McMillan missing'; END IF; END $$;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, s42.src, b, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Wooden Ships listing ref 31270, BJ Dec 29 2026', now()
  FROM s42 CROSS JOIN LATERAL (VALUES
    (c, 'design_name', '"Spirit 42"'::jsonb, 'designed'), (c, 'brand', '"Spirit Yachts"', 'designed'), (c, 'vessel_type', '"sail"', 'designed'),
    (c, 'hull_material', '"Wood/epoxy, cold moulded"', 'designed'),
    (h, 'year_built', '2013', 'as_built'), (h, 'loa_ft', '41.83', 'as_built'), (h, 'lwl_ft', '34.25', 'as_built'), (h, 'beam_ft', '11.33', 'as_built'),
    (h, 'draft_max_ft', '6.08', 'as_built'), (h, 'displacement_lb', '20900', 'as_built'), (h, 'ballast_lb', '6834', 'as_built'),
    (h, 'sail_area_sqft', '1060', 'as_built'), (h, 'rig', '"gaff yawl"', 'as_built'), (h, 'keel_type', '"Long fin lead keel, blade rudder"', 'as_built'),
    (h, 'hull_material', '"Douglas fir strip plank, two diagonal layers of khaya, epoxy sheathed"', 'as_built'),
    (h, 'vessel_type', '"sail"', 'as_built')) x(e, a, v, b)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = x.e AND y.attribute = x.a AND y.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s42.src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), note
  FROM s42 CROSS JOIN LATERAL (VALUES (sm, c, 'designed', 'Spirit 42, Sean McMillan'), (c, sy, 'built_by', 'Spirit 42, Spirit Yachts, Ipswich'),
       (h, c, 'instance_of_design', 'the 2013 gaff yawl, Wooden Ships ref 31270'), (h, sy, 'hull_built_by', 'Spirit Yachts Ltd, 2013')) x(f, t, rel, note)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);

SELECT 'Brewer boats added now: ' || (SELECT count(*) FROM nb) || ' (12.8: ' || (SELECT count(*) FROM nb WHERE cl = 'Brewer 12.8') || ', 44: ' || (SELECT count(*) FROM nb WHERE cl = 'Brewer 44') || ')';
SELECT e.label || ': ' || (SELECT count(*) FROM core.claim c WHERE c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.status = 'accepted') || ' facts, '
       || (SELECT count(*) FROM core.relationship r WHERE (r.from_entity = e.entity_id OR r.to_entity = e.entity_id) AND r.recorded_to IS NULL AND r.status = 'accepted') || ' links'
  FROM core.entity e WHERE e.merged_into IS NULL AND e.label IN ('Dieter Empacher', 'Yachtwerft Glückstadt', 'Palmer Johnson 40', 'Brewer 12.8', 'Brewer 44', 'KAIROS (Nautor Swan 57 1982) [hull 43]', 'Spirit 42', 'Spirit 42 gaff yawl (2013) [Wooden Ships ref 31270]')
 ORDER BY 1;
COMMIT;
