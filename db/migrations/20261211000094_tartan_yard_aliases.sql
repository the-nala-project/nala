-- The Nala Project: migration 94. Yards that built Tartans under other names (Dec 11, 2026).
-- Confirmed by BJ Dec 11, 2026 ("link all that info this gold"); history in research/tartan_history.md.
--   Douglass & McLeod Plastics (Grand River, Ohio) built the early Tartans (27, 34C) before the name Tartan Marine; USCG spells it
--     DOUGLASS & MCLEOD PLASTIC, DOUGLAS & MCLEOD PLASTICS, DOUGLASS AND MCLEOD CORP ... (about 75 boats in the Nov 2026 file).
--   Navstar Marine: Tartan's owner's name 1991-93 (about 95 boats). JATOMA (USCG 996207, 1993, 46.2 ft) is filed under it.
--   Fairport Yachts / Fairport Marine: the parent of Tartan and C&C from 1996 (about 320 boats), so it maps to both.
-- NOT "Douglas Marine Corp" (a power boat yard). Matching is on the normalized name (letters and digits only, contained in the
-- USCG builder), so "Douglass & McLeod" covers "...Plastics Corp"; "Douglas" and "and" spellings need their own rows.
-- A USCG boat still lands on a design only when its registered length fits a design of that builder.
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, confirmed_by, confirmed_on) VALUES
  ('builder', 'Douglass & McLeod',   '{Tartan Marine}', 'confirmed', 'Douglass & McLeod Plastics, Grand River OH: early Tartans', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Douglas & McLeod',    '{Tartan Marine}', 'confirmed', 'USCG spelling of Douglass & McLeod', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Douglass and McLeod', '{Tartan Marine}', 'confirmed', 'USCG spelling of Douglass & McLeod', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Douglas and McLeod',  '{Tartan Marine}', 'confirmed', 'USCG spelling of Douglass & McLeod', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Navstar Marine',      '{Tartan Marine}', 'confirmed', 'Tartan''s owner 1991-93', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Fairport Yachts',     '{Tartan Marine,C&C Yachts}', 'confirmed', 'Parent of Tartan and C&C from 1996', 'Bernard', DATE '2026-12-11'),
  ('builder', 'Fairport Marine',     '{Tartan Marine,C&C Yachts}', 'confirmed', 'Parent of Tartan and C&C from 1996', 'Bernard', DATE '2026-12-11')
ON CONFLICT (kind, alias) DO NOTHING;
