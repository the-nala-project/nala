-- The Nala Project: migration 70 — pictures with their credit still to come (BJ Dec 2 2026: "just put them out there,
-- I'll edit it later"; "take the guard off"). The licence guard now also accepts 'Credit pending', so BJ's class-note
-- pictures can go up before he has their credits. They stay easy to find and fix:
--   SELECT design_id, title FROM bronze.image WHERE license ~* '^credit pending';
-- add_images.sh updates the credit when it is run again with a filled-in credits.csv.
ALTER TABLE bronze.image DROP CONSTRAINT IF EXISTS image_license_check;
ALTER TABLE bronze.image ADD CONSTRAINT image_license_check
  CHECK (license ~* '^(public domain|pd|cc0|cc[- ]by|own work|used with permission|credit pending)');
