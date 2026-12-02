-- The Nala Project: migration 63 — power polish #1: power hulls filed on sail classes move to power classes, by HIN.
-- The fleet matched USCG boats to classes by builder and length alone, so Sabre's power boats (Sabreline and the
-- Salon/Hardtop Expresses), Hinckley Picnic Boats and Little Harbor WhisperJets landed on the sail classes of the same
-- length. The hull identification number tells them apart: Sabre's HIN maker code is HWS and the next letters name the
-- line (HWSL = Sabreline, HWSX = express, HWSF = flybridge/sedan; plain digits = the sailboats, e.g. HWS42 = Sabre 42 /
-- 426); Hinckley's Picnic Boat is HRH36 / THC36 from 1994 (and any Hinckley 38 built after 1990); Little Harbor's 1996-on 36/38/40 are WhisperJets (LHB).
-- Class names for the new power classes are read from the HIN codes and build years (Sabre's heritage-models page,
-- BJ's notes Dec 2): BJ may rename them. Each move retires the old class link (append-only) and records why.
-- Lyman-Morse is left alone: too few hulls to tell sail from power by HIN.

-- 1. New power classes (built by the same yard), each with vessel_type power and a power style
CREATE TEMP TABLE nc (label text, builder text, style text, note text) ON COMMIT DROP;
INSERT INTO nc VALUES
  ('Sabreline 36',            'Sabre Yachts',   'trawler',     'Sabreline 36 "Fast Trawler", Sabre''s first power boat (1989); HIN HWSL6'),
  ('Sabreline 36 Express',    'Sabre Yachts',   'express',     'HIN HWSX6, 1996-2003'),
  ('Sabreline 36 Sedan',      'Sabre Yachts',   'sedan',       'HIN HWSF6, 2001-2006 (flybridge sedan)'),
  ('Sabreline 47',            'Sabre Yachts',   'motor yacht', 'HIN HWSL7, 1996-2006'),
  ('Sabre 40 Express',        'Sabre Yachts',   'express',     'Sabre 40 Sedan / Express, HIN HWSL4, 2009-2015'),
  ('Sabre 34 Hardtop Express','Sabre Yachts',   'express',     'HIN HWSX4, 2006-2008'),
  ('Sabre 48 Salon Express',  'Sabre Yachts',   'express',     'HIN HWS48, 2011-2015'),
  ('Sabre 52 Salon Express',  'Sabre Yachts',   'express',     'HIN HWSX5, 2007-2011'),
  ('Sabre 54 Salon Express',  'Sabre Yachts',   'express',     'HIN HWS54, 2014-2015'),
  ('Little Harbor WhisperJet 36', 'Little Harbor', 'downeast', 'Ted Hood''s waterjet Downeast express (Hamilton jets)'),
  ('Little Harbor WhisperJet 38', 'Little Harbor', 'downeast', 'Ted Hood''s waterjet Downeast express (Hamilton jets); Hinckley built it into the early 2000s'),
  ('Little Harbor WhisperJet 40', 'Little Harbor', 'downeast', 'Ted Hood''s waterjet Downeast express (Hamilton jets)');

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', nc.label, 'migration:63' FROM nc
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = nc.label AND e.merged_into IS NULL);

-- the builder link, copied from a sister class of the same yard
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status,
                               decided_by, decided_at, decision_reason)
SELECT d.entity_id, b.to_entity, 'built_by', 'migration:63', 'curator', 'curator_observed', 'accepted',
       'migration:63', now(), 'power class split from its sail sister by HIN (migration 63)'
  FROM nc JOIN core.entity d ON d.entity_type = 'design' AND d.label = nc.label AND d.merged_into IS NULL
  JOIN LATERAL (SELECT r.to_entity FROM core.relationship r JOIN core.entity s ON s.entity_id = r.from_entity
                 WHERE r.rel_type = 'built_by' AND r.recorded_to IS NULL AND r.status = 'accepted' AND s.entity_type = 'design'
                   AND s.label = CASE nc.builder WHEN 'Sabre Yachts' THEN 'Sabre 38 Express' ELSE 'Little Harbor 53' END LIMIT 1) b ON true
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = d.entity_id AND x.rel_type = 'built_by' AND x.recorded_to IS NULL);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, a.attr, to_jsonb(a.val), 'curator_observed', 'migration:63', 'curator', 'curator_observed', 'accepted',
       'migration:63', now(), 'power class split by HIN (migration 63)', now(), nc.note
  FROM nc JOIN core.entity d ON d.entity_type = 'design' AND d.label = nc.label AND d.merged_into IS NULL
 CROSS JOIN LATERAL (VALUES ('vessel_type', 'power'), ('power_style', nc.style)) a(attr, val)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);
-- WhisperJets are jet boats
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, 'drive_type', to_jsonb('jet'::text), 'curator_observed', 'migration:63', 'curator', 'curator_observed', 'accepted',
       'migration:63', now(), 'WhisperJet = Hamilton waterjets (BJ Dec 2)', now(), NULL
  FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label LIKE 'Little Harbor WhisperJet %'
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = 'drive_type' AND c.recorded_to IS NULL);

-- 2. The moves: hulls on FROM class whose HIN starts with the pattern (or, with no pattern, built in the years) go to TO class
CREATE TEMP TABLE mv (from_cls text, hin_re text, y0 int, y1 int, to_cls text) ON COMMIT DROP;
INSERT INTO mv VALUES
  ('Sabre 363',        '^HWSL6',        NULL, NULL, 'Sabreline 36'),
  ('Sabre 363',        '^HWSX6',        NULL, NULL, 'Sabreline 36 Express'),
  ('Sabre 363',        '^HWSF6',        NULL, NULL, 'Sabreline 36 Sedan'),
  ('Sabre 402',        '^HWSL4',        NULL, NULL, 'Sabre 40 Express'),
  ('Sabre 47',         '^HWSL7',        NULL, NULL, 'Sabreline 47'),
  ('Sabre 47',         '^HWS48',        NULL, NULL, 'Sabre 48 Salon Express'),
  ('Sabre 53',         '^HWSX5',        NULL, NULL, 'Sabre 52 Salon Express'),
  ('Sabre 53',         '^HWS54',        NULL, NULL, 'Sabre 54 Salon Express'),
  ('Sabre 35',         '^HWSX4',        NULL, NULL, 'Sabre 34 Hardtop Express'),
  ('Sabre 38 Express', '^HWS38',        2003, 2012, 'Sabre 386'),          -- sailboats that landed on the power class
  ('Sabre 38 Express', '^HWS38',        NULL, 1995, 'Sabre 38'),
  ('Hinckley 38',      '^(HRH36|THC36)', NULL, NULL, 'Hinckley Picnic Boat'),
  ('Hinckley 38',      NULL,            1990, NULL, 'Hinckley Picnic Boat'),   -- no HIN: the sail 38 is 1969-71
  ('Little Harbor 36', NULL,            1996, NULL, 'Little Harbor WhisperJet 36'),
  ('Little Harbor 38', NULL,            1996, NULL, 'Little Harbor WhisperJet 38'),
  ('Little Harbor 40', NULL,            1996, NULL, 'Little Harbor WhisperJet 40');

CREATE TEMP TABLE todo ON COMMIT DROP AS
SELECT DISTINCT ON (r.rel_id) r.*, t.entity_id AS new_design, mv.from_cls, mv.to_cls
  FROM mv
  JOIN core.entity f ON f.entity_type = 'design' AND f.label = mv.from_cls AND f.merged_into IS NULL
  JOIN core.entity t ON t.entity_type = 'design' AND t.label = mv.to_cls AND t.merged_into IS NULL
  JOIN core.relationship r ON r.to_entity = f.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  LEFT JOIN LATERAL (SELECT upper(c.value_text) hin FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'hin'
                        AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1) h ON true
  LEFT JOIN LATERAL (SELECT c.value_num::int yr FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                        AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1) y ON true
 WHERE (mv.hin_re IS NULL OR h.hin ~ mv.hin_re)
   AND (mv.y0 IS NULL OR y.yr >= mv.y0) AND (mv.y1 IS NULL OR y.yr <= mv.y1)
   AND (mv.hin_re IS NOT NULL OR y.yr IS NOT NULL)
 ORDER BY r.rel_id;

INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator,
                               asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, note)
SELECT t.from_entity, t.new_design, 'instance_of_design', t.role, t.valid_period, t.source_id, t.locator,
       t.asserted_by, t.asserted_kind, t.confidence, t.status, 'migration:63', now(),
       format('power/sail split by HIN: %s -> %s (migration 63)', t.from_cls, t.to_cls),
       concat_ws('; ', t.note, format('moved from %s (rel %s)', t.from_cls, t.rel_id))
  FROM todo t
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = t.from_entity AND x.to_entity = t.new_design
                      AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL AND x.status <> 'rejected');

UPDATE core.relationship r SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:63',
       decided_at = clock_timestamp(), decision_reason = format('moved to %s by HIN (migration 63)', t.to_cls)
  FROM todo t WHERE r.rel_id = t.rel_id;
