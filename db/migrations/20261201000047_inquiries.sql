-- The Nala Project: migration 47 — inquiries from the services pages (BJ Dec 1 2026, road to 3.0).
-- A buyer asking for a research report, a broker asking about pedigree pages, an owner getting ready to sell.
-- BJ answers each one by email himself. Kept: the email they give, the boat, their message. No owner names are asked for.

CREATE TABLE member.inquiry (
    inquiry_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kind       text NOT NULL CHECK (kind IN ('research', 'broker', 'owner')),
    email      text NOT NULL CHECK (length(email) BETWEEN 5 AND 200 AND email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
    boat       text CHECK (boat IS NULL OR length(boat) <= 300),
    message    text NOT NULL CHECK (length(btrim(message)) BETWEEN 10 AND 4000 AND member.no_card_digits(message)),
    created_at timestamptz NOT NULL DEFAULT now(),
    status     text NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'answered', 'closed')),
    note       text CHECK (note IS NULL OR length(note) <= 2000)   -- BJ's own note
);
CREATE INDEX inquiry_new ON member.inquiry (created_at) WHERE status = 'new';
CREATE INDEX inquiry_email ON member.inquiry (email, created_at);
COMMENT ON TABLE member.inquiry IS 'Service inquiries from /services pages (migration 47); BJ answers by email';

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT, INSERT ON member.inquiry TO nala_web;
    GRANT USAGE, SELECT ON SEQUENCE member.inquiry_inquiry_id_seq TO nala_web;
  END IF;
END $$;
