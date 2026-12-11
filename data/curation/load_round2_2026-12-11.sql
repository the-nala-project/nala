-- Round 2 of BJ's Dec 11 2026 video list: new classes, builders, designer, Verissimo hull, videos.
-- BJ Dec 11: Hinckley Pilot 35 is a Hinckley class; John Alden is a new designer (Alden 63 Verissimo);
-- Verissimo = Goetz hull, Derecktor interior; Able = another Maine builder with no hulls yet;
-- USCG build year wins. Verissimo video = 6sbsN1m1SF4 (BJ, Dec 11; corrected from the Courtship link).
-- Rerunnable: every insert skips what is already there.
\set ON_ERROR_STOP on
BEGIN;

-- 1. entities
INSERT INTO core.entity (entity_type, label, created_by)
SELECT v.t, v.l, 'curator:bj' FROM (VALUES
  ('design', 'Hinckley Pilot 35'), ('design', 'Alden 63'),
  ('party', 'John G. Alden'), ('party', 'Goetz Custom Boats'), ('party', 'Able Custom Yachts')) v(t, l)
WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = v.t AND lower(e.label) = lower(v.l) AND e.merged_into IS NULL);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'Verissimo', 'curator:bj'
WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.attribute = 'official_number' AND c.value = to_jsonb('1069601'::text) AND c.recorded_to IS NULL);

CREATE TEMP TABLE ent AS
SELECT DISTINCT ON (k) k, entity_id FROM (
  SELECT e.label AS k, e.entity_id FROM core.entity e
   WHERE e.merged_into IS NULL AND e.entity_type IN ('design', 'party')
     AND e.label IN ('Hinckley Pilot 35', 'Alden 63', 'John G. Alden', 'Goetz Custom Boats', 'Able Custom Yachts', 'Hinckley', 'Derecktor Shipyards')
  UNION ALL
  SELECT 'Verissimo', e.entity_id FROM core.entity e
   WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND (e.label = 'Verissimo' OR EXISTS
     (SELECT 1 FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'official_number' AND c.value = to_jsonb('1069601'::text) AND c.recorded_to IS NULL))
) x ORDER BY k, entity_id;
SELECT k, entity_id FROM ent ORDER BY k;

-- 2. claims
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT ent.entity_id, v.a, v.val, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), v.why, now()
  FROM (VALUES
  ('Hinckley Pilot 35', 'vessel_type', to_jsonb('sail'::text), 'BJ Dec 11 2026: Pilot 35 is a Hinckley class'),
  ('Hinckley Pilot 35', 'design_name', to_jsonb('Pilot 35'::text), 'BJ Dec 11 2026'),
  ('Hinckley Pilot 35', 'brand', to_jsonb('Hinckley'::text), 'BJ Dec 11 2026'),
  ('Alden 63', 'vessel_type', to_jsonb('sail'::text), 'BJ Dec 11 2026: Verissimo, Alden 63'),
  ('Alden 63', 'design_name', to_jsonb('Alden 63'::text), 'BJ Dec 11 2026'),
  ('Alden 63', 'brand', to_jsonb('Alden'::text), 'BJ Dec 11 2026'),
  ('John G. Alden', 'party_role', to_jsonb('naval_architect'::text), 'BJ Dec 11 2026: new designer John Alden'),
  ('John G. Alden', 'party_name', to_jsonb('John G. Alden'::text), 'BJ Dec 11 2026'),
  ('Goetz Custom Boats', 'party_role', to_jsonb('builder'::text), 'BJ Dec 11 2026: Verissimo is a Goetz hull'),
  ('Goetz Custom Boats', 'party_name', to_jsonb('Goetz Custom Boats'::text), 'BJ Dec 11 2026'),
  ('Goetz Custom Boats', 'location', to_jsonb('Bristol, Rhode Island'::text), 'BJ Dec 11 2026'),
  ('Able Custom Yachts', 'party_role', to_jsonb('builder'::text), 'BJ Dec 11 2026: another Maine builder, no hulls yet'),
  ('Able Custom Yachts', 'party_name', to_jsonb('Able Custom Yachts'::text), 'BJ Dec 11 2026'),
  ('Able Custom Yachts', 'location', to_jsonb('Maine'::text), 'BJ Dec 11 2026'),
  ('Verissimo', 'name', to_jsonb('VERISSIMO'::text), 'USCG 1069601'),
  ('Verissimo', 'official_number', to_jsonb('1069601'::text), 'USCG 1069601'),
  ('Verissimo', 'year_built', to_jsonb(1998), 'USCG build year wins (BJ Dec 11 2026)'),
  ('Verissimo', 'hull_no', to_jsonb('DGG00002F898'::text), 'USCG 1069601'),
  ('Verissimo', 'call_sign', to_jsonb('WDE7173'::text), 'USCG 1069601'),
  ('Verissimo', 'home_port', to_jsonb('JAMESTOWN, RI'::text), 'USCG 1069601'),
  ('Verissimo', 'loa_ft', to_jsonb(62.7), 'USCG 1069601'),
  ('Verissimo', 'beam_ft', to_jsonb(16.5), 'USCG 1069601'),
  ('Verissimo', 'hull_material', to_jsonb('Fiberglass'::text), 'USCG 1069601'),
  ('Verissimo', 'construction_detail', to_jsonb('Goetz hull, Derecktor interior'::text), 'BJ Dec 11 2026')
  ) v(k, a, val, why) JOIN ent ON ent.k = v.k
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = ent.entity_id AND c.attribute = v.a AND c.recorded_to IS NULL AND c.status <> 'rejected');

-- 3. relationships
INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f.entity_id, t.entity_id, v.r, v.role, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), v.note
  FROM (VALUES
  ('Hinckley Pilot 35', 'Hinckley', 'built_by', NULL, 'BJ Dec 11 2026'),
  ('John G. Alden', 'Alden 63', 'designed', NULL, 'BJ Dec 11 2026'),
  ('Verissimo', 'Alden 63', 'instance_of_design', NULL, 'BJ Dec 11 2026'),
  ('Verissimo', 'Goetz Custom Boats', 'hull_built_by', 'hull', 'BJ Dec 11 2026: Goetz hull'),
  ('Verissimo', 'Derecktor Shipyards', 'hull_built_by', 'interior', 'BJ Dec 11 2026: Derecktor interior')
  ) v(fk, tk, r, role, note)
  JOIN ent f ON f.k = v.fk JOIN ent t ON t.k = v.tk
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f.entity_id AND x.to_entity = t.entity_id AND x.rel_type = v.r AND x.recorded_to IS NULL AND x.status <> 'rejected');

-- 4. videos
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT ent.entity_id, v.u, v.ch, v.t, v.s FROM (VALUES
  ('Hinckley Pilot 35', 'https://www.youtube.com/watch?v=pzd4ibBOUS0', 'BoatFools Sailing', 'Why This Vintage Hinckley Is a Deal at $58K', 1),
  ('Alden 63', 'https://www.youtube.com/watch?v=6sbsN1m1SF4', 'Wellington Yachts', 'SOLD: Verissimo, Custom Alden 63 (WYP Video V2)', 1)
  ) v(k, u, ch, t, s) JOIN ent ON ent.k = v.k
ON CONFLICT (entity_id, url) DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT ent.entity_id, 'https://www.youtube.com/watch?v=6sbsN1m1SF4', 'Wellington Yachts', 'SOLD: Verissimo, Custom Alden 63 (WYP Video V2)', NULL, 'USCG 1069601: 1998, 62.7 ft (matches the video)' FROM ent WHERE k = 'Verissimo'
ON CONFLICT (hull_id, url) DO NOTHING;

SELECT (SELECT count(*) FROM ent) AS entities_found, (SELECT count(*) FROM gold.entity_video) AS entity_videos, (SELECT count(*) FROM gold.hull_video) AS hull_videos;
COMMIT;
