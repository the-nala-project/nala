-- The Nala Project: migration 46 — page views on the public site, for the admin traffic page (BJ, Dec 1 2026).
-- One row per public page served. Deliberately NOT kept: IP address, full user-agent string, cookies, query strings,
-- sign-in tokens (the path is stored as /signin/*). Enough to answer "who reads what, and is it people or crawlers?".

CREATE TABLE member.page_view (
    view_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    at         timestamptz NOT NULL DEFAULT now(),
    path       text NOT NULL CHECK (length(path) <= 300),
    status     smallint NOT NULL,
    visitor    text NOT NULL CHECK (visitor IN ('person', 'crawler')),
    agent      text NOT NULL CHECK (length(agent) <= 40),   -- browser family (Chrome, Safari...) or crawler name (Googlebot...)
    mobile     boolean NOT NULL DEFAULT false,
    referrer   text CHECK (referrer IS NULL OR length(referrer) <= 200)   -- the other site's host name only
);
CREATE INDEX page_view_at ON member.page_view (at);
COMMENT ON TABLE member.page_view IS 'Public page views (migration 46): path, status, person/crawler, browser family, referrer host. No IPs, no cookies.';

-- the web app writes rows; member-schema default privileges cover this, granted here too in case they were set by another role
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT, INSERT ON member.page_view TO nala_web;
  END IF;
END $$;
