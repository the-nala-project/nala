-- The Nala Project: migration 60 — "marks" (BJ Dec 1 2026): designer portraits (ideally at the helm), builder logos and crests,
-- and class sail emblems. bronze.image gains depicts 'party' (a portrait or logo of a designer or builder, party_id set) and
-- 'emblem' (a class's sail insignia, design_id set), and kind 'emblem'. Loaded by infra/envs/live/add_mark.sh with a credit.
ALTER TABLE bronze.image DROP CONSTRAINT IF EXISTS image_depicts_check;
ALTER TABLE bronze.image ADD CONSTRAINT image_depicts_check CHECK (depicts IN ('sistership', 'designer_work', 'boat', 'party', 'emblem'));
ALTER TABLE bronze.image DROP CONSTRAINT IF EXISTS image_kind_check;
ALTER TABLE bronze.image ADD CONSTRAINT image_kind_check
  CHECK (kind IN ('photo', 'brochure', 'sail_plan', 'line_drawing', 'interior', 'portrait', 'logo', 'emblem'));
