-- The Nala Project: migration 59 — "Featured on video": videos that toured THAT boat (BACKLOG, BJ Dec 1 2026).
-- A plain link out (the creator keeps the view); added by BJ on the console's Videos tab, shown once accepted.
-- Never the owner next to it; never contact details copied from a video description. No money either way.
CREATE TABLE gold.hull_video (
    hull_id   uuid NOT NULL REFERENCES core.entity(entity_id),
    url       text NOT NULL CHECK (url ~ '^https://(www\.)?(youtube\.com/watch\?v=[A-Za-z0-9_-]{11}|youtu\.be/[A-Za-z0-9_-]{11}|vimeo\.com/[0-9]+)$'),
    channel   text NOT NULL,       -- e.g. 'Yacht Hunters'
    title     text NOT NULL,       -- e.g. 'EP7: Around the world in a Hinckley Bermuda 40'
    published date,
    status    text NOT NULL DEFAULT 'accepted' CHECK (status IN ('proposed', 'accepted', 'rejected')),
    note      text,                -- how we know it is her (e.g. 'name on the transom at 3:12')
    added_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (hull_id, url)
);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON gold.hull_video TO nala_web;
  END IF;
END $$;
