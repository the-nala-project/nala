-- The Nala Project: migration 92. USCG often misspells Hinckley as "Hinkley" (Dec 11, 2026).
-- Example: ANYTIME, 1972 Bermuda 40 Mk III yawl (USCG 541420, hull 1360), builder "HENRY R HINKLEY & CO".
-- About 15 boats in the Nov 2026 USCG file use that spelling. Confirmed by BJ Dec 11, 2026 ("add the alais").
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, confirmed_by, confirmed_on) VALUES
  ('builder', 'Hinkley', '{Hinckley}', 'confirmed',
   'USCG misspelling, e.g. HENRY R HINKLEY & CO', 'Bernard', DATE '2026-12-11')
ON CONFLICT (kind, alias) DO NOTHING;
