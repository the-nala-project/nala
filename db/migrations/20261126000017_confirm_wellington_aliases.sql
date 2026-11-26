-- The Nala Project: migration 17 — BJ confirms the Wellington builder aliases from migration 16 (Nov 26, 2026: "agree all questions").
-- Knud Reimers is a designer, not a builder: marked ambiguous, never linked as a builder.
-- Hylas and Little Harbor are confirmed as brand-builder names; the actual yards (Queen Long; Taiwan hulls) wait for sources.
UPDATE ref.name_alias
   SET status = 'ambiguous',
       note = 'Knud H. Reimers is the DESIGNER; builder of the SK22 unknown. Do not link as builder.'
 WHERE kind = 'builder' AND alias = 'Knud Reimers' AND status = 'proposed';

UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE kind = 'builder' AND status = 'proposed'
   AND alias IN ('Little Harbor','Hylas','Palmer Johnson','Bristol Boatyard','Royal Huisman',
                 'Lyman Morse','Lyman-Morse','Ta Shing Yacht Building','Sabre Yachts','Green Marine',
                 'Oyster Yachts','Oyster','Passport','Alerion Yachts','Alerion','Gunboat','Artisan Boatworks');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 36 THEN
    RAISE EXCEPTION 'expected 36 confirmed rows';
  END IF;
END $$;
