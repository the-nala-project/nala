-- The Nala Project: migration 98 — permissions on file (BJ Dec 30 2026: "put it in the curator admin area"). What owners,
-- photographers and builders have said yes to, in their words, with how and when. A buyer of the site will ask for it.
-- Adds a table only; the curator console's Permissions tab reads and adds rows. Rows are never deleted.
CREATE TABLE IF NOT EXISTS ref.permission (
  permission_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  given_on      date NOT NULL,
  who           text NOT NULL CHECK (length(who) BETWEEN 1 AND 200),
  subject       text NOT NULL DEFAULT '' CHECK (length(subject) <= 200),   -- the boat, class or builder it is about
  allowed       text NOT NULL CHECK (length(allowed) BETWEEN 1 AND 500),   -- what they allowed
  how           text NOT NULL DEFAULT '' CHECK (length(how) <= 200),       -- e.g. Facebook Messenger, email
  words         text NOT NULL DEFAULT '' CHECK (length(words) <= 2000),    -- their words, short
  proof         text NOT NULL DEFAULT '' CHECK (length(proof) <= 300),     -- where the screenshot or email is kept
  status        text NOT NULL DEFAULT 'given' CHECK (status IN ('given', 'asked')),
  entered_by    text NOT NULL DEFAULT '',
  entered_at    timestamptz NOT NULL DEFAULT now()
);
COMMENT ON TABLE ref.permission IS 'Permissions on file (migration 98): who said yes to what, in their words. Never deleted.';
-- No rows here: the repository is public. BJ adds them on the Permissions tab (the first ones are in business/PERMISSIONS.md, kept private).
