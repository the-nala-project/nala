-- The Nala Project: migration 71 — the Nautor Swan 44 (S&S), BJ's "non-Hinckley poster child" and "THE regatta boat"
-- (Dec 2 2026). Sparkman & Stephens design #2112, built by Nautor in Finland 1972-1978, 76 boats. Not to be confused with the
-- 1989 Frers Swan 44 Mk II. Facts from Wikipedia (which cites sailboatdata.com and sailboat.guide). No hulls on file yet:
-- the registry and listing runs link them as they turn up.

INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'WP-SWAN44', 'press', 'https://en.wikipedia.org/wiki/Swan_44', 'Swan 44 (Wikipedia)', 'Wikipedia', 'GREEN_LICENSED', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'WP-SWAN44');

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Nautor Swan 44', 'migration:71'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 44' AND merged_into IS NULL);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT d.entity_id, a.attr, a.val, 'curator_observed', 'curator', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 2 2026: Swan 44 class (migration 71)', now(), s.source_id
  FROM core.entity d CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'WP-SWAN44') s
 CROSS JOIN (VALUES ('design_name', '"Nautor Swan 44"'::jsonb), ('brand', '"Nautor Swan"'), ('vessel_type', '"sail"'),
                    ('design_number', '"S&S 2112"'), ('design_year', '1972'), ('hulls_built', '76'),
                    ('loa_ft', '44.0'), ('lwl_ft', '33.89'), ('beam_ft', '12.58'), ('draft_max_ft', '7.4'),
                    ('displacement_lb', '28000'), ('ballast_lb', '12600'), ('sail_area_sqft', '930'),
                    ('hull_material', '"Fiberglass"'), ('design_era', '"classic"')) a(attr, val)
 WHERE d.entity_type = 'design' AND d.label = 'Nautor Swan 44' AND d.merged_into IS NULL
   AND EXISTS (SELECT 1 FROM core.attribute_def x WHERE x.attribute = a.attr)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- built by Nautor's Swan; designed by Sparkman & Stephens
INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status,
                               decided_by, decided_at, source_id)
SELECT f.entity_id, t.entity_id, r.rel, '(,)', 'curator', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       (SELECT source_id FROM bronze.source WHERE tag = 'WP-SWAN44')
  FROM (VALUES ('built_by', 'design', 'Nautor Swan 44', 'party', 'Nautor''s Swan'),
               ('designed', 'party', 'Sparkman & Stephens', 'design', 'Nautor Swan 44')) r(rel, ft, fl, tt, tl)
  JOIN core.entity f ON f.entity_type = r.ft AND f.label = r.fl AND f.merged_into IS NULL
  JOIN core.entity t ON t.entity_type = r.tt AND t.label = r.tl AND t.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f.entity_id AND x.to_entity = t.entity_id
                     AND x.rel_type = r.rel AND x.recorded_to IS NULL);
