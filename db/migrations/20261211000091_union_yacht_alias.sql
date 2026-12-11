-- The Nala Project: migration 91. USCG files some Little Harbor hulls under the Taiwan yard "Union Yacht Co Ltd" (Dec 11, 2026).
-- Example: SEPTEMBER MORN, Little Harbor 42 hull #2 (USCG 911243, HIN LHB42002K686) and TYBEE III (USCG 922610) were left out of
-- the USCG snapshot because that name was not a tracked builder. Confirmed by BJ Dec 11, 2026 ("add the tweak to the builder").
-- The USCG design match still needs the registered length to fit a Little Harbor design, so other Union-built boats do not attach.
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, confirmed_by, confirmed_on) VALUES
  ('builder', 'Union Yacht Co', '{Little Harbor}', 'confirmed',
   'Taiwan yard (Tan Shui) that built Little Harbor hulls; USCG spells it UNION YACHT CO LTD', 'Bernard', DATE '2026-12-11')
ON CONFLICT (kind, alias) DO NOTHING;
