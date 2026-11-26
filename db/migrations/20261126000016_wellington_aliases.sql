-- The Nala Project: migration 16 — proposed builder aliases seen on Wellington Yacht Partners pages (Nov 26, 2026).
-- All 'proposed': BJ confirms. Variants map to one builder (Lyman Morse = Lyman-Morse; Oyster = Oyster Yachts; Alerion = Alerion Yachts).
INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  ('builder','Little Harbor',            '{Little Harbor}',            'proposed', 'Ted Hood; hulls built in Taiwan, finished in the US (hull_completed_by)'),
  ('builder','Hylas',                    '{Hylas}',                    'proposed', 'Built by Queen Long Marine, Taiwan (to verify)'),
  ('builder','Palmer Johnson',           '{Palmer Johnson}',           'proposed', 'Alden-designed 78'),
  ('builder','Knud Reimers',             '{Knud Reimers}',             'proposed', 'Knud H. Reimers is the designer; builder of the SK22 to verify'),
  ('builder','Bristol Boatyard',         '{Bristol Boatyard}',         'proposed', NULL),
  ('builder','Royal Huisman',            '{Royal Huisman}',            'proposed', NULL),
  ('builder','Lyman Morse',              '{Lyman-Morse}',              'proposed', 'Spelling variant'),
  ('builder','Lyman-Morse',              '{Lyman-Morse}',              'proposed', NULL),
  ('builder','Ta Shing Yacht Building',  '{Ta Shing}',                 'proposed', 'Taswell builder (Taiwan)'),
  ('builder','Sabre Yachts',             '{Sabre Yachts}',             'proposed', NULL),
  ('builder','Green Marine',             '{Green Marine}',             'proposed', NULL),
  ('builder','Oyster Yachts',            '{Oyster Yachts}',            'proposed', NULL),
  ('builder','Oyster',                   '{Oyster Yachts}',            'proposed', 'Short form'),
  ('builder','Passport',                 '{Passport Yachts}',          'proposed', NULL),
  ('builder','Alerion Yachts',           '{Alerion Yachts}',           'proposed', NULL),
  ('builder','Alerion',                  '{Alerion Yachts}',           'proposed', 'Short form'),
  ('builder','Gunboat',                  '{Gunboat}',                  'proposed', NULL),
  ('builder','Artisan Boatworks',        '{Artisan Boatworks}',        'proposed', NULL)
ON CONFLICT (kind, alias) DO NOTHING;
