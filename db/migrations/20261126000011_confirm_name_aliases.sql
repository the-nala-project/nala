-- The Nala Project: migration 11 — BJ confirms 12 ref.name_alias rows (Nov 26, 2026: "Confirm all 12").
-- The 2 Tripp rows stay 'ambiguous' (Bill Tripp Jr. vs III: decided per boat).
UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND alias NOT IN ('Bill Tripp', 'Tripp');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 12 THEN
    RAISE EXCEPTION 'expected 12 confirmed rows';
  END IF;
END $$;
