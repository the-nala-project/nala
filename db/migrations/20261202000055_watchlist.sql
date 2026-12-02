-- The Nala Project: migration 55 — watchlist and digest (MEMBER_FLOWS §7). A signed-in member watches a class or a boat;
-- (member.watch from migration 12 belongs to the paid Tracking subscription and stays as it is.)
-- the digest (console --digest, run weekly) emails what changed since their last digest: new listings and asking prices,
-- new facts on a watched boat, a new State of the Fleet edition. Free for members; unwatch any time; no owner data in it.
CREATE TABLE member.watch_item (
    customer_id uuid NOT NULL REFERENCES member.customer(customer_id),
    kind        text NOT NULL CHECK (kind IN ('class', 'hull')),
    entity_id   uuid NOT NULL REFERENCES core.entity(entity_id),
    created_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (customer_id, entity_id)
);
CREATE TABLE member.digest_sent (
    customer_id uuid NOT NULL REFERENCES member.customer(customer_id),
    sent_at     timestamptz NOT NULL DEFAULT now(),
    items       int NOT NULL,
    PRIMARY KEY (customer_id, sent_at)
);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT, INSERT, DELETE ON member.watch_item TO nala_web;
    GRANT SELECT ON member.digest_sent TO nala_web;
  END IF;
END $$;
