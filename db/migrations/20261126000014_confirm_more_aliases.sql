-- The Nala Project: migration 14 — BJ confirms the 7 aliases from migration 13 (Nov 26, 2026: "Yes, do that first").
UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND alias IN ('Ted Gozzard','Van de Stadt','Hank Hinckley','Gozzard Yachts','Kanter Yachts','Shannon','Ocean Cruising Yachts');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 19 THEN
    RAISE EXCEPTION 'expected 19 confirmed rows';
  END IF;
END $$;
