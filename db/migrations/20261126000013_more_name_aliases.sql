-- The Nala Project: migration 13 — proposed ref.name_alias rows for names the first load could not link (Nov 26, 2026).
-- All 'proposed': BJ confirms. Tripp stays ambiguous (migration 10).
INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  ('designer','Ted Gozzard',          '{Ted Gozzard}',          'proposed', 'Gozzard 37A'),
  ('designer','Van de Stadt',         '{Van de Stadt}',         'proposed', 'E.G. van de Stadt / Van de Stadt Design (Samoa 47): person vs firm to check'),
  ('designer','Hank Hinckley',        '{Hank Hinckley}',        'proposed', 'OC42; Henry R. Hinckley''s son? to verify'),
  ('builder', 'Gozzard Yachts',       '{Gozzard Yachts}',       'proposed', NULL),
  ('builder', 'Kanter Yachts',        '{Kanter Yachts}',        'proposed', 'Bougainvillea 62'),
  ('builder', 'Shannon',              '{Shannon Yachts}',       'proposed', 'Shannon 47/52'),
  ('builder', 'Ocean Cruising Yachts','{Ocean Cruising Yachts}','proposed', 'Builder of the Hank Hinckley OC42 (to verify)');
