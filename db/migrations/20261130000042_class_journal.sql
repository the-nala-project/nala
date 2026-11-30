-- The Nala Project: migration 42 — class journal and member sign-in (BJ, Nov 30 2026; spec business/CLASS_JOURNAL.md).
-- Owners share regattas and events, stories and cruises, and yard / service tips on each class. Posts wait for BJ's
-- approval in the curator console. Posters appear under a display name they choose; the site never links a person
-- to a particular boat unless they choose to (owner-name rule). Sign-in is by a one-time emailed link: no passwords.
-- The web app (nala_web) may SELECT/INSERT/UPDATE member.* but never DELETE, so links and sessions are spent / revoked.

-- 1. Members: migration 34 already added display_name, email_verified and status; posts need a tidy display name
ALTER TABLE member.customer ADD CONSTRAINT customer_display_name_shape
  CHECK (display_name IS NULL OR (length(btrim(display_name)) BETWEEN 2 AND 40 AND display_name !~ '[<>@]'));

-- 2. One-time sign-in links: only a hash of the token is stored; each link works once, for 30 minutes
CREATE TABLE member.signin_link (
    token_hash   bytea PRIMARY KEY,
    customer_id  uuid NOT NULL REFERENCES member.customer,
    next_path    text CHECK (next_path IS NULL OR next_path ~ '^/[A-Za-z0-9/_.?=&%-]*$'),
    display_name text,   -- the name a newcomer asked for: applied only once the link proves the email is theirs
    created_at   timestamptz NOT NULL DEFAULT now(),
    expires_at   timestamptz NOT NULL DEFAULT now() + interval '30 minutes',
    used_at      timestamptz
);
CREATE INDEX signin_link_customer ON member.signin_link (customer_id, created_at);

-- 3. Signed-in sessions (a cookie holds the token; the database keeps its hash). 30 days; sign-out revokes
CREATE TABLE member.web_session (
    session_hash bytea PRIMARY KEY,
    customer_id  uuid NOT NULL REFERENCES member.customer,
    created_at   timestamptz NOT NULL DEFAULT now(),
    expires_at   timestamptz NOT NULL DEFAULT now() + interval '30 days',
    revoked_at   timestamptz
);

-- 4. Class journal posts
CREATE TABLE member.journal_post (
    post_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    design_id      uuid NOT NULL REFERENCES core.entity(entity_id),
    customer_id    uuid NOT NULL REFERENCES member.customer,
    kind           text NOT NULL CHECK (kind IN ('event','story','yard_tip')),
    title          text NOT NULL CHECK (length(btrim(title)) BETWEEN 3 AND 120),
    body           text NOT NULL CHECK (length(btrim(body)) BETWEEN 10 AND 5000 AND member.no_card_digits(body)),
    -- regattas and events
    event_date     date,
    place          text CHECK (place IS NULL OR length(place) <= 120),
    results        text CHECK (results IS NULL OR length(results) <= 1000),
    -- yard and service tips: who did the work, where, what, roughly what it cost, when
    yard_name      text CHECK (yard_name IS NULL OR length(yard_name) <= 120),
    yard_place     text CHECK (yard_place IS NULL OR length(yard_place) <= 120),
    work           text CHECK (work IS NULL OR length(work) <= 200),
    cost_low       numeric(10,0) CHECK (cost_low IS NULL OR cost_low >= 0),
    cost_high      numeric(10,0) CHECK (cost_high IS NULL OR cost_high >= 0),
    work_date      date,
    -- BJ's review
    status         text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','withdrawn')),
    decided_by     text,
    decided_at     timestamptz,
    decision_note  text,
    created_at     timestamptz NOT NULL DEFAULT now(),
    CHECK (kind <> 'event'    OR (event_date IS NOT NULL AND place IS NOT NULL)),
    CHECK (kind <> 'yard_tip' OR (yard_name IS NOT NULL AND work IS NOT NULL)),
    CHECK (cost_low IS NULL OR cost_high IS NULL OR cost_low <= cost_high),
    CHECK (status = 'pending' OR status = 'withdrawn' OR decided_at IS NOT NULL)
);
CREATE INDEX journal_post_class ON member.journal_post (design_id, status, created_at DESC);
CREATE INDEX journal_post_queue ON member.journal_post (status, created_at) WHERE status = 'pending';
CREATE INDEX journal_post_member ON member.journal_post (customer_id, created_at DESC);

COMMENT ON TABLE member.journal_post IS 'Class journal (migration 42): owner posts per class, shown only once BJ approves them';
