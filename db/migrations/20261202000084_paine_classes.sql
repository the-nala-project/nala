-- Chuck Paine classes from BJ's hand-gathered notes (paine_morris_input.rtfd, Dec 2 2026): Morris 46, Justine, 42, 38 and the Intrepid 40, with
-- their published figures; Linda's too, in place of the figures worked out from boats on file. The Morris 42 (1997, Paine) is not the M42 (S&S).
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'BJ-PAINE', 'press', 'https://www.chuckpaine.com/', 'Chuck Paine notes, Dec 2 2026', 'curator''s notes', 'GREEN_LICENSED', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'BJ-PAINE');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', l, 'migration:84' FROM unnest(ARRAY['Morris 46','Morris Justine','Morris 42','Morris 38','Intrepid 40']) l
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = l AND e.merged_into IS NULL);
UPDATE core.claim c SET recorded_to = clock_timestamp(), status = 'superseded' FROM core.entity e
 WHERE e.entity_id = c.entity_id AND e.entity_type = 'design' AND e.label = 'Morris Linda' AND e.merged_into IS NULL
   AND c.attribute IN ('loa_ft','beam_ft') AND c.asserted_by = 'computed:class_figures' AND c.recorded_to IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT d.entity_id, a.attr, a.val, 'designed', 'curator', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'BJ''s Chuck Paine notes (migration 84)', now(), s.source_id
  FROM (VALUES
  ('Morris 46','design_year','1994'::jsonb),
  ('Morris 46','hulls_built','14'::jsonb),
  ('Morris 46','loa_ft','45.92'::jsonb),
  ('Morris 46','lwl_ft','34.5'::jsonb),
  ('Morris 46','beam_ft','13.0'::jsonb),
  ('Morris 46','draft_max_ft','5.5'::jsonb),
  ('Morris 46','displacement_lb','23500'::jsonb),
  ('Morris 46','ballast_lb','8630'::jsonb),
  ('Morris 46','sail_area_sqft','879'::jsonb),
  ('Morris 46','vessel_type','"sail"'::jsonb),
  ('Morris 46','hull_material','"Fiberglass"'::jsonb),
  ('Morris 46','design_name','"Morris 46"'::jsonb),
  ('Morris 46','brand','"Morris"'::jsonb),
  ('Morris Justine','design_year','1983'::jsonb),
  ('Morris Justine','hulls_built','33'::jsonb),
  ('Morris Justine','keel_type','"Fin (shoal draft)"'::jsonb),
  ('Morris Justine','engine_make','"Volvo Penta"'::jsonb),
  ('Morris Justine','engine_model','"2003"'::jsonb),
  ('Morris Justine','engine_hp','28'::jsonb),
  ('Morris Justine','engine_fuel','"diesel"'::jsonb),
  ('Morris Justine','fuel_gal','37'::jsonb),
  ('Morris Justine','loa_ft','36.25'::jsonb),
  ('Morris Justine','lwl_ft','29.5'::jsonb),
  ('Morris Justine','beam_ft','11.58'::jsonb),
  ('Morris Justine','draft_max_ft','4.5'::jsonb),
  ('Morris Justine','displacement_lb','15600'::jsonb),
  ('Morris Justine','ballast_lb','6500'::jsonb),
  ('Morris Justine','sail_area_sqft','627'::jsonb),
  ('Morris Justine','vessel_type','"sail"'::jsonb),
  ('Morris Justine','hull_material','"Fiberglass"'::jsonb),
  ('Morris Justine','design_name','"Morris Justine"'::jsonb),
  ('Morris Justine','brand','"Morris"'::jsonb),
  ('Morris 42','design_year','1997'::jsonb),
  ('Morris 42','keel_type','"Fin with rudder on skeg"'::jsonb),
  ('Morris 42','loa_ft','42.0'::jsonb),
  ('Morris 42','lwl_ft','33.5'::jsonb),
  ('Morris 42','beam_ft','12.52'::jsonb),
  ('Morris 42','draft_max_ft','6.5'::jsonb),
  ('Morris 42','displacement_lb','19400'::jsonb),
  ('Morris 42','ballast_lb','8815'::jsonb),
  ('Morris 42','sail_area_sqft','758'::jsonb),
  ('Morris 42','sail_area_displacement','16.86'::jsonb),
  ('Morris 42','ballast_displacement','45.44'::jsonb),
  ('Morris 42','displacement_length','230.37'::jsonb),
  ('Morris 42','comfort_ratio','28.72'::jsonb),
  ('Morris 42','capsize_screening','1.87'::jsonb),
  ('Morris 42','hull_speed_kn','7.76'::jsonb),
  ('Morris 42','pounds_per_inch','1498.63'::jsonb),
  ('Morris 42','vessel_type','"sail"'::jsonb),
  ('Morris 42','hull_material','"Fiberglass"'::jsonb),
  ('Morris 42','design_name','"Morris 42"'::jsonb),
  ('Morris 42','brand','"Morris"'::jsonb),
  ('Morris 38','design_year','1985'::jsonb),
  ('Morris 38','keel_type','"Fin (shoal draft)"'::jsonb),
  ('Morris 38','loa_ft','37.42'::jsonb),
  ('Morris 38','lwl_ft','29.5'::jsonb),
  ('Morris 38','beam_ft','11.58'::jsonb),
  ('Morris 38','draft_max_ft','5.5'::jsonb),
  ('Morris 38','displacement_lb','15602'::jsonb),
  ('Morris 38','ballast_lb','6000'::jsonb),
  ('Morris 38','ballast_displacement','38.46'::jsonb),
  ('Morris 38','displacement_length','271.31'::jsonb),
  ('Morris 38','comfort_ratio','28.98'::jsonb),
  ('Morris 38','capsize_screening','1.86'::jsonb),
  ('Morris 38','hull_speed_kn','7.28'::jsonb),
  ('Morris 38','pounds_per_inch','1220.61'::jsonb),
  ('Morris 38','vessel_type','"sail"'::jsonb),
  ('Morris 38','hull_material','"Fiberglass"'::jsonb),
  ('Morris 38','design_name','"Morris 38"'::jsonb),
  ('Morris 38','brand','"Morris"'::jsonb),
  ('Intrepid 40','design_year','1981'::jsonb),
  ('Intrepid 40','keel_type','"Fin"'::jsonb),
  ('Intrepid 40','loa_ft','40.0'::jsonb),
  ('Intrepid 40','lwl_ft','32.75'::jsonb),
  ('Intrepid 40','beam_ft','12.58'::jsonb),
  ('Intrepid 40','draft_max_ft','5.7'::jsonb),
  ('Intrepid 40','displacement_lb','20065'::jsonb),
  ('Intrepid 40','ballast_lb','7400'::jsonb),
  ('Intrepid 40','sail_area_sqft','749'::jsonb),
  ('Intrepid 40','sail_area_displacement','16.29'::jsonb),
  ('Intrepid 40','ballast_displacement','36.88'::jsonb),
  ('Intrepid 40','displacement_length','255.01'::jsonb),
  ('Intrepid 40','comfort_ratio','30.47'::jsonb),
  ('Intrepid 40','capsize_screening','1.86'::jsonb),
  ('Intrepid 40','hull_speed_kn','7.67'::jsonb),
  ('Intrepid 40','pounds_per_inch','1472.1'::jsonb),
  ('Intrepid 40','vessel_type','"sail"'::jsonb),
  ('Intrepid 40','hull_material','"Fiberglass"'::jsonb),
  ('Intrepid 40','design_name','"Intrepid 40"'::jsonb),
  ('Intrepid 40','brand','"Intrepid"'::jsonb),
  ('Morris Linda','design_year','1985'::jsonb),
  ('Morris Linda','hulls_built','16'::jsonb),
  ('Morris Linda','keel_type','"Long keel"'::jsonb),
  ('Morris Linda','loa_ft','28.0'::jsonb),
  ('Morris Linda','lwl_ft','23.33'::jsonb),
  ('Morris Linda','beam_ft','9.17'::jsonb),
  ('Morris Linda','draft_max_ft','4.33'::jsonb),
  ('Morris Linda','displacement_lb','8300'::jsonb),
  ('Morris Linda','ballast_lb','3600'::jsonb),
  ('Morris Linda','sail_area_sqft','378'::jsonb),
  ('Morris Linda','vessel_type','"sail"'::jsonb),
  ('Morris Linda','hull_material','"Fiberglass"'::jsonb)) a(cls, attr, val)
  JOIN core.entity d ON d.entity_type = 'design' AND d.label = a.cls AND d.merged_into IS NULL
  JOIN core.attribute_def x ON x.attribute = a.attr AND 'design' = ANY (x.entity_types)
 CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'BJ-PAINE' LIMIT 1) s
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL AND c.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, source_id)
SELECT f.entity_id, t.entity_id, r.rel, '(,)', 'curator', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), (SELECT source_id FROM bronze.source WHERE tag = 'BJ-PAINE' LIMIT 1)
  FROM (SELECT 'designed' rel, 'party' ft, 'Chuck Paine' fl, 'design' tt, c tl FROM unnest(ARRAY['Morris 46','Morris Justine','Morris 42','Morris 38','Intrepid 40']) c
        UNION ALL SELECT 'built_by', 'design', c, 'party', CASE WHEN c LIKE 'Intrepid%' THEN 'Intrepid Yachts' ELSE 'Morris Yachts' END FROM unnest(ARRAY['Morris 46','Morris Justine','Morris 42','Morris 38','Intrepid 40']) c) r
  JOIN core.entity f ON f.entity_type = r.ft AND f.label = r.fl AND f.merged_into IS NULL
  JOIN core.entity t ON t.entity_type = r.tt AND t.label = r.tl AND t.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f.entity_id AND x.to_entity = t.entity_id AND x.rel_type = r.rel AND x.recorded_to IS NULL);
