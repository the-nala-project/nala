-- The Nala Project: migration 93. Keep the USCG "Hull Shape" column (Dec 11, 2026).
-- USCG marks a sailboat in Hull Shape ("Sail (Distinct Keel)" / "Sail (Faired Keel)": 73,769 boats in Nov 2026), while
-- Propulsion Type is blank for most boats and says "Sail" for only 1,278. The loader read Propulsion Type alone, so most
-- documented sailboats by builders we don't track were left out (found via SEPTEMBER MORN and ANYTIME). BJ Dec 11: "fix that".
ALTER TABLE bronze.uscg_vessel ADD COLUMN IF NOT EXISTS hull_shape text;
COMMENT ON COLUMN bronze.uscg_vessel.hull_shape IS 'USCG Hull Shape: Ship | Box | Sail (Distinct Keel) | Sail (Faired Keel). Sail here = sailboat.';
