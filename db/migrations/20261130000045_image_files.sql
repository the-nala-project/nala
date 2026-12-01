-- The Nala Project: migration 45 — photos stored in the database, so BJ adds them without a release (BJ, Nov 30 2026).
-- Until now an image's bytes lived in bronze_local/images/, copied into the app image at build time: every new picture
-- needed a release. Now `infra/envs/live/add_images.sh` puts the file in bronze.image_file and the site serves it from there.
-- role: 'header' = the picture at the top of the class's pages (one per class), 'gallery' = the pictures below it.

CREATE TABLE bronze.image_file (
    image_id  bigint PRIMARY KEY REFERENCES bronze.image(image_id) ON DELETE CASCADE,
    bytes     bytea NOT NULL,
    added_at  timestamptz NOT NULL DEFAULT now()
);
COMMENT ON TABLE bronze.image_file IS 'Image bytes for pictures added by add_images.sh (migration 45); older images are files in the app image';

-- BJ's own photos and pictures used with the owner's permission are allowed too (the credit line says which)
ALTER TABLE bronze.image DROP CONSTRAINT IF EXISTS image_license_check;
ALTER TABLE bronze.image ADD CONSTRAINT image_license_check
  CHECK (license ~* '^(public domain|pd|cc0|cc[- ]by|own work|used with permission)');

ALTER TABLE bronze.image
  ADD COLUMN role    text CHECK (role IN ('header', 'gallery')),
  ADD COLUMN sort    int NOT NULL DEFAULT 100,
  ADD COLUMN caption text;
CREATE UNIQUE INDEX image_one_header_per_design ON bronze.image (design_id) WHERE role = 'header' AND status = 'accepted';
