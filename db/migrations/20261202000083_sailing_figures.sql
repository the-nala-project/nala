-- BJ, Dec 2 2026: the published sailing figures as facts of their own, imported when a source gives them. Not on every boat;
-- nothing here works one out from other facts. On the class or on the hull (a hull's own wins).
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('sail_area_displacement', '{hull,design}', 'number', NULL,    false, 'Sail area / displacement, as published'),
  ('ballast_displacement',   '{hull,design}', 'number', '%',     false, 'Ballast / displacement, percent, as published'),
  ('displacement_length',    '{hull,design}', 'number', NULL,    false, 'Displacement / length, as published'),
  ('comfort_ratio',          '{hull,design}', 'number', NULL,    false, 'Comfort ratio (Ted Brewer), as published'),
  ('capsize_screening',      '{hull,design}', 'number', NULL,    false, 'Capsize screening formula, as published'),
  ('hull_speed_kn',          '{hull,design}', 'number', 'kn',    false, 'Hull speed, as published'),
  ('pounds_per_inch',        '{hull,design}', 'number', 'lb/in', false, 'Pounds per inch immersion, as published')
ON CONFLICT (attribute) DO NOTHING;
