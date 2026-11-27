-- The Nala Project: migration 23 — BJ confirms builder codes (HIN manufacturer codes) from migration 22 (Nov 26, 2026).
-- Confirmed: each seen on 3+ USCG boats with one clear builder. Left 'proposed': codes seen on only 2-4 boats.
-- CTY is Catalina's code (171 boats in Canada); it was linked to Morris by a dealer name ("BOB MORRIS YACHT SALES").

UPDATE ref.builder_mic SET status = 'ambiguous', note = 'CTY = Catalina (banned brand); dealer name "Bob Morris Yacht Sales" misled the match. Never use.'
 WHERE mic = 'CTY';

UPDATE ref.builder_mic SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND mic IN ('HRH','THC','TMY','LHB','MJE','NHN','SBC','HWS','PAI','TSQ','PAJ','PAS','XYG','ZKR');

DO $$ BEGIN
  -- codes are learned from the USCG load; on an empty database (production rebuild) the replay brings them instead
  IF EXISTS (SELECT 1 FROM ref.builder_mic) AND (SELECT count(*) FROM ref.builder_mic WHERE status = 'confirmed') <> 14 THEN
    RAISE EXCEPTION 'expected 14 confirmed builder codes';
  END IF;
END $$;
