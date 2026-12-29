-- BJ Dec 28 2026: Spirit Yachts, "these three first": the Spirit C44, C50 and C65 (the Cruise range), each its own class.
-- Figures from each model's page on spirityachts.com; metric figures converted to feet and pounds. Designer: Sean McMillan, who draws
-- every Spirit himself. No boats yet: the scraper and loader now pick Spirits up on every broker site, 29 to 70 ft. Adds only; rerunnable.
\set ON_ERROR_STOP on
BEGIN;

CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('SPIRIT-C44', 'https://spirityachts.com/yacht/spirit-c44/', 'Spirit C44', 'Spirit Yachts'),
  ('SPIRIT-C50', 'https://spirityachts.com/yacht/spirit-c50/', 'Spirit C50', 'Spirit Yachts'),
  ('SPIRIT-C65', 'https://spirityachts.com/yacht/spirit-c65/', 'Spirit C65', 'Spirit Yachts'),
  ('YACHTDE-SPIRIT47CR', 'https://www.yacht.de/en/yachts/cruising-yachts/spirit-47cr-heartbeat-accelerator-under-sail/', 'Spirit 47CR', 'Yacht (Germany)');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, CASE WHEN pub = 'Spirit Yachts' THEN 'builder' ELSE 'press' END, url, title, pub, 'YELLOW_OK', now()
  FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Spirit Yachts'), ('party', 'Sean McMillan'),
                                       ('design', 'Spirit C44'), ('design', 'Spirit C50'), ('design', 'Spirit C65')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Spirit Yachts' AND merged_into IS NULL) AS sy,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sean McMillan' AND merged_into IS NULL) AS sm,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'YACHTDE-SPIRIT47CR') AS yd;

-- the designer
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT sm, a, v, yd, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Spirit Yachts, BJ Dec 28 2026', now()
  FROM k, (VALUES ('party_name', '"Sean McMillan"'::jsonb), ('party_role', '"naval_architect"')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = sm AND x.attribute = a AND x.recorded_to IS NULL);

-- the three classes
CREATE TEMP TABLE d (model text, tag text, a text, v jsonb) ON COMMIT DROP;
INSERT INTO d VALUES
  ('Spirit C44', 'SPIRIT-C44', 'loa_ft', '44'), ('Spirit C44', 'SPIRIT-C44', 'lwl_ft', '30.17'), ('Spirit C44', 'SPIRIT-C44', 'beam_ft', '10.83'),
  ('Spirit C44', 'SPIRIT-C44', 'draft_max_ft', '7.58'), ('Spirit C44', 'SPIRIT-C44', 'displacement_lb', '16535'),
  ('Spirit C44', 'SPIRIT-C44', 'sail_area_sqft', '975'), ('Spirit C44', 'SPIRIT-C44', 'rig', '"sloop"'),
  ('Spirit C50', 'SPIRIT-C50', 'loa_ft', '49.08'), ('Spirit C50', 'SPIRIT-C50', 'lwl_ft', '34.42'), ('Spirit C50', 'SPIRIT-C50', 'beam_ft', '11.5'),
  ('Spirit C50', 'SPIRIT-C50', 'draft_max_ft', '6.73'), ('Spirit C50', 'SPIRIT-C50', 'displacement_lb', '20768'),
  ('Spirit C50', 'SPIRIT-C50', 'sail_area_sqft', '969'), ('Spirit C50', 'SPIRIT-C50', 'rig', '"sloop"'),
  ('Spirit C65', 'SPIRIT-C65', 'loa_ft', '64.83'), ('Spirit C65', 'SPIRIT-C65', 'lwl_ft', '46.92'), ('Spirit C65', 'SPIRIT-C65', 'beam_ft', '14.08'),
  ('Spirit C65', 'SPIRIT-C65', 'draft_max_ft', '9.17'), ('Spirit C65', 'SPIRIT-C65', 'displacement_lb', '35274'),
  ('Spirit C65', 'SPIRIT-C65', 'sail_area_sqft', '1615'), ('Spirit C65', 'SPIRIT-C65', 'rig', '"sloop"');
INSERT INTO d SELECT m, t, a, v FROM (VALUES ('Spirit C44', 'SPIRIT-C44'), ('Spirit C50', 'SPIRIT-C50'), ('Spirit C65', 'SPIRIT-C65')) x(m, t)
  CROSS JOIN (VALUES ('brand', '"Spirit Yachts"'::jsonb), ('vessel_type', '"sail"'), ('hull_material', '"Wood/epoxy, cold moulded"'),
                     ('keel_type', '"Fin keel with bulb"')) f(a, v);
INSERT INTO d SELECT model, tag, 'design_name', to_jsonb(model) FROM (SELECT DISTINCT model, tag FROM d) z;

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e.entity_id, d.a, d.v, b.source_id, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(),
       'the builder''s published figures, ' || d.model || ', BJ Dec 28 2026', now()
  FROM d JOIN core.entity e ON e.entity_type = 'design' AND e.label = d.model AND e.merged_into IS NULL
  JOIN s ON s.tag = d.tag JOIN bronze.source b ON b.url = s.url
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e.entity_id AND x.attribute = d.a AND x.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT z.f, z.t, z.rel, b.source_id, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Spirit Cruise range, Sean McMillan design, built at Ipswich'
  FROM k CROSS JOIN (VALUES ('Spirit C44', 'SPIRIT-C44'), ('Spirit C50', 'SPIRIT-C50'), ('Spirit C65', 'SPIRIT-C65')) m(model, tag)
  JOIN core.entity e ON e.entity_type = 'design' AND e.label = m.model AND e.merged_into IS NULL
  JOIN s ON s.tag = m.tag JOIN bronze.source b ON b.url = s.url
  CROSS JOIN LATERAL (VALUES (k.sm, e.entity_id, 'designed'), (e.entity_id, k.sy, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = z.f AND x.to_entity = z.t AND x.rel_type = z.rel AND x.recorded_to IS NULL);

SELECT e.label AS class, count(c.*) AS facts
  FROM core.entity e LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.status = 'accepted'
 WHERE e.entity_type = 'design' AND e.label IN ('Spirit C44', 'Spirit C50', 'Spirit C65') AND e.merged_into IS NULL GROUP BY 1 ORDER BY 1;
COMMIT;
