-- The Nala Project: migration 72 — the classic Swan line (BJ Dec 2 2026: "we need to research the Swan line better ...
-- nothing under 35 or more than 70 ft"; the Swan 44 is his non-Hinckley poster child, migration 71).
-- Every Nautor's Swan production model first built 1966-1999, 35-70 ft: Sparkman & Stephens (1966-79), Ron Holland (1978-90)
-- and German Frers (1981 on). Facts from Wikipedia: each model's own article where we read it (full specs), else the models
-- table on the Nautor's Swan article (designer, years, number built). Where the two disagree on years, the models table wins.
-- Existing classes are reused (Swan 43, Nautor Swan 371, Nautor Swan 47 Mk Ii = the S&S 47-2); the modern Nautor Swan 53
-- (2013) is left alone and the 1986 Frers boat is "Nautor Swan 53 Mk I". Over 70 ft (76, 77, 80, 82, 112) and the Nautor
-- motorsailers and power cruisers are left out. Re-run gold.split_modern(2000, 'rule:1999-split') afterwards: the 48 Frers,
-- 56, 57 RS, 68 and 40 Frers ran past 1999.

-- Ron Holland joins the designers; Nautor's Swan's spellings; Nautor admits from 35 ft
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Ron Holland', 'migration:72'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Ron Holland' AND merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a, ARRAY['Nautor''s Swan'], 'confirmed', 'BJ Dec 2 2026 (migration 72)', current_date, 'BJ', current_date
  FROM unnest(ARRAY['Nautor''s Swan', 'Nautors Swan', 'Nautor Swan', 'Nautor', 'Oy Nautor Ab', 'Nautor Ab', 'Nautor Oy']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a);

INSERT INTO ref.builder_min_loa (builder, pattern, min_loa_ft, note)
VALUES ('Nautor''s Swan', 'nautor', 35, 'BJ Dec 2 2026: the Swan line from 35 to 70 ft (migration 72)')
ON CONFLICT (builder) DO NOTHING;

CREATE TEMP TABLE swan (label text, reuse text, designer text, yr int, built int, url text, facts jsonb) ON COMMIT DROP;
INSERT INTO swan VALUES
 -- read from the model's own article
 ('Nautor Swan 36', NULL, 'Sparkman & Stephens', 1967, 90, 'https://en.wikipedia.org/wiki/Swan_36',
  '{"loa_ft":36,"lwl_ft":25.5,"beam_ft":9.67,"draft_max_ft":6.0,"displacement_lb":15400,"design_number":"S&S 1710"}'),
 ('Nautor Swan 36 Frers', NULL, 'German Frers', 1988, 55, 'https://en.wikipedia.org/wiki/Swan_36-2',
  '{"loa_ft":36.61,"lwl_ft":29.72,"beam_ft":11.97,"draft_max_ft":6.92,"displacement_lb":14770,"ballast_lb":5600,"sail_area_sqft":624}'),
 ('Nautor Swan 37', NULL, 'Sparkman & Stephens', 1970, 59, 'https://en.wikipedia.org/wiki/Swan_37',
  '{"loa_ft":37,"lwl_ft":27.33,"beam_ft":10.0,"draft_max_ft":6.4,"ballast_lb":7300}'),
 ('Nautor Swan 38', NULL, 'Sparkman & Stephens', 1974, 116, 'https://en.wikipedia.org/wiki/Swan_38_(yacht)',
  '{"loa_ft":38.25,"lwl_ft":28.71,"beam_ft":11.55,"draft_max_ft":6.3,"displacement_lb":18300,"ballast_lb":7100,"sail_area_sqft":667,"design_number":"S&S 2167"}'),
 ('Nautor Swan 40', NULL, 'Sparkman & Stephens', 1970, 51, 'https://en.wikipedia.org/wiki/Swan_40',
  '{"loa_ft":39.3,"lwl_ft":28.54,"beam_ft":10.83,"draft_max_ft":6.7,"displacement_lb":19000,"ballast_lb":7900,"sail_area_sqft":709,"design_number":"S&S 2025"}'),
 ('Nautor Swan 40 Frers', NULL, 'German Frers', 1992, 58, 'https://en.wikipedia.org/wiki/Swan_40_Frers',
  '{"loa_ft":40.25,"lwl_ft":32.43,"beam_ft":12.92,"draft_max_ft":7.04,"displacement_lb":19400,"ballast_lb":6990,"sail_area_sqft":830}'),
 ('Nautor Swan 41', NULL, 'Sparkman & Stephens', 1973, 61, 'https://en.wikipedia.org/wiki/Swan_41',
  '{"loa_ft":41.01,"lwl_ft":30.25,"beam_ft":11.94,"draft_max_ft":6.9,"displacement_lb":23800,"ballast_lb":9700,"sail_area_sqft":794,"design_number":"S&S 2150"}'),
 ('Nautor Swan 43', 'Swan 43', 'Sparkman & Stephens', 1969, 67, 'https://en.wikipedia.org/wiki/Swan_43',
  '{"loa_ft":42.78,"lwl_ft":31.0,"beam_ft":11.67,"draft_max_ft":7.16,"displacement_lb":19850,"ballast_lb":10400,"sail_area_sqft":821,"design_number":"S&S 1973"}'),
 ('Nautor Swan 44 Frers', NULL, 'German Frers', 1989, 69, 'https://en.wikipedia.org/wiki/Swan_44_Frers',
  '{"loa_ft":44.0,"lwl_ft":34.58,"beam_ft":13.67,"sail_area_sqft":890}'),
 ('Nautor Swan 46', NULL, 'German Frers', 1983, 109, 'https://en.wikipedia.org/wiki/Swan_46_Mk_I',
  '{"loa_ft":47.08,"lwl_ft":37.83,"beam_ft":14.42,"draft_max_ft":8.2,"displacement_lb":31300,"ballast_lb":11400,"sail_area_sqft":978}'),
 ('Nautor Swan 47', NULL, 'Sparkman & Stephens', 1975, 70, 'https://en.wikipedia.org/wiki/Swan_47',
  '{"loa_ft":47.83,"lwl_ft":36.24,"beam_ft":13.76,"draft_max_ft":7.8,"displacement_lb":32400,"ballast_lb":15500}'),
 ('Nautor Swan 48', NULL, 'Sparkman & Stephens', 1971, 46, 'https://en.wikipedia.org/wiki/Swan_48',
  '{"loa_ft":47.92,"lwl_ft":37.25,"beam_ft":13.67,"draft_max_ft":8.0,"displacement_lb":36000,"design_number":"S&S 2079"}'),
 ('Nautor Swan 53 Mk I', NULL, 'German Frers', 1986, 50, 'https://en.wikipedia.org/wiki/Swan_53_Mk_I',
  '{"loa_ft":53.0,"lwl_ft":43.06,"beam_ft":15.51,"draft_max_ft":10.2,"displacement_lb":44000,"ballast_lb":18518,"sail_area_sqft":1342}'),
 ('Nautor Swan 55', NULL, 'Sparkman & Stephens', 1970, 16, 'https://en.wikipedia.org/wiki/Swan_55',
  '{"loa_ft":54.63,"lwl_ft":38.48,"beam_ft":14.21,"draft_max_ft":8.0,"displacement_lb":45600,"ballast_lb":17000}'),
 ('Nautor Swan 57', NULL, 'Sparkman & Stephens', 1977, 49, 'https://en.wikipedia.org/wiki/Swan_57',
  '{"loa_ft":57.41,"lwl_ft":45.81,"beam_ft":15.85,"draft_max_ft":9.1,"displacement_lb":49500,"ballast_lb":18900,"design_number":"S&S 2297"}'),
 ('Nautor Swan 65', NULL, 'Sparkman & Stephens', 1972, 41, 'https://en.wikipedia.org/wiki/Swan_65',
  '{"loa_ft":64.6,"lwl_ft":47.03,"beam_ft":16.3,"draft_max_ft":9.5}'),
 ('Nautor Swan 371', 'Nautor Swan 371', 'Ron Holland', 1979, 87, 'https://en.wikipedia.org/wiki/Swan_371',
  '{"loa_ft":37.0,"lwl_ft":29.7,"beam_ft":11.4,"draft_max_ft":6.8,"displacement_lb":16100,"ballast_lb":5701}'),
 -- from the models table on the Nautor's Swan article
 ('Nautor Swan 39', NULL, 'Ron Holland', 1978, 33, NULL, '{}'),
 ('Nautor Swan 391', NULL, 'Ron Holland', 1981, 52, NULL, '{}'),
 ('Nautor Swan 411', NULL, 'Sparkman & Stephens', 1977, 42, NULL, '{}'),
 ('Nautor Swan 42', NULL, 'Ron Holland', 1980, 38, NULL, '{}'),
 ('Nautor Swan 431', NULL, 'Sparkman & Stephens', 1976, 32, NULL, '{}'),
 ('Nautor Swan 43 Holland', NULL, 'Ron Holland', 1985, 28, NULL, '{}'),
 ('Nautor Swan 441', NULL, 'Ron Holland', 1978, 45, NULL, '{}'),
 ('Nautor Swan 46 Mk II', NULL, 'German Frers', 1989, 28, NULL, '{}'),
 ('Nautor Swan 47 Mk II', 'Nautor Swan 47 Mk Ii', 'Sparkman & Stephens', 1976, 10, NULL, '{}'),
 ('Nautor Swan 48 Frers', NULL, 'German Frers', 1995, 57, NULL, '{}'),
 ('Nautor Swan 51', NULL, 'German Frers', 1981, 36, NULL, '{}'),
 ('Nautor Swan 55 CC', NULL, 'German Frers', 1990, 22, NULL, '{}'),
 ('Nautor Swan 56', NULL, 'German Frers', 1996, 46, NULL, '{}'),
 ('Nautor Swan 57 CC', NULL, 'German Frers', 1990, 22, NULL, '{}'),
 ('Nautor Swan 57 RS', NULL, 'German Frers', 1996, 10, NULL, '{}'),
 ('Nautor Swan 59', NULL, 'German Frers', 1984, 21, NULL, '{}'),
 ('Nautor Swan 60', NULL, 'German Frers', 1994, NULL, NULL, '{}'),
 ('Nautor Swan 61', NULL, 'German Frers', 1985, 14, NULL, '{}'),
 ('Nautor Swan 651', NULL, 'German Frers', 1982, 19, NULL, '{}'),
 ('Nautor Swan 68', NULL, 'German Frers', 1991, 24, NULL, '{}');

-- one source per article read, plus the Nautor's Swan models table
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT DISTINCT 'WP-' || regexp_replace(coalesce(s.url, 'https://en.wikipedia.org/wiki/Nautor%27s_Swan'), '^.*/wiki/', ''), 'press',
       coalesce(s.url, 'https://en.wikipedia.org/wiki/Nautor%27s_Swan'),
       coalesce(replace(regexp_replace(s.url, '^.*/wiki/', ''), '_', ' '), 'Nautor''s Swan models') || ' (Wikipedia)', 'Wikipedia', 'GREEN_LICENSED', now()
  FROM swan s
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = coalesce(s.url, 'https://en.wikipedia.org/wiki/Nautor%27s_Swan'));

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', s.label, 'migration:72' FROM swan s
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label IN (s.label, s.reuse));

CREATE TEMP TABLE swan_id ON COMMIT DROP AS
SELECT s.*, e.entity_id AS did,
       (SELECT source_id FROM bronze.source b WHERE b.url = coalesce(s.url, 'https://en.wikipedia.org/wiki/Nautor%27s_Swan') ORDER BY source_id LIMIT 1) AS src
  FROM swan s JOIN LATERAL (SELECT entity_id FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL
                              AND e.label IN (s.label, s.reuse) ORDER BY e.label = coalesce(s.reuse, s.label) DESC LIMIT 1) e ON true;

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT i.did, f.key, f.value, 'curator_observed', 'curator', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 2 2026: the classic Swan line (migration 72)', now(), i.src
  FROM swan_id i
 CROSS JOIN LATERAL jsonb_each(i.facts || jsonb_strip_nulls(jsonb_build_object(
          'brand', 'Nautor Swan', 'vessel_type', 'sail', 'hull_material', 'Fiberglass', 'design_year', i.yr, 'hulls_built', i.built))) f
 WHERE EXISTS (SELECT 1 FROM core.attribute_def x WHERE x.attribute = f.key)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = i.did AND c.attribute = f.key AND c.recorded_to IS NULL);

-- built by Nautor's Swan; designed by the designer
INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status,
                               decided_by, decided_at, source_id)
SELECT r.f, r.t, r.rel, '(,)', 'curator', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), r.src
  FROM (SELECT i.did AS f, b.entity_id AS t, 'built_by' AS rel, i.src FROM swan_id i
          JOIN core.entity b ON b.entity_type = 'party' AND b.label = 'Nautor''s Swan' AND b.merged_into IS NULL
        UNION ALL
        SELECT d.entity_id, i.did, 'designed', i.src FROM swan_id i
          JOIN core.entity d ON d.entity_type = 'party' AND d.label = i.designer AND d.merged_into IS NULL) r
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = r.f AND x.to_entity = r.t AND x.rel_type = r.rel
                     AND x.recorded_to IS NULL AND x.status <> 'rejected');
