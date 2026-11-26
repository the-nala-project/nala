-- The Nala Project: migration 12 — "lookup tables" (decision 48, BJ Nov 26, 2026)
-- Two kinds:
--   1. Boat world (naval architect, builder, yard, yacht club, marina): VIEWS over claims, so facts stay
--      sourced, dated and curated (one source of truth). They read like classic lookup tables.
--   2. Business (customer, purchase, subscription, payment reference): plain relational tables in a
--      separate schema `member`. NO financial data: card handling is Stripe's; we keep Stripe IDs only.

-- ===========================================================================
-- 1. Party roles: the lookup that says what a party is (one firm can hold several roles)
-- ===========================================================================
CREATE TABLE ref.party_role (
    role         text PRIMARY KEY,
    description  text NOT NULL
);
INSERT INTO ref.party_role VALUES
  ('naval_architect', 'Yacht designer: person or design firm'),
  ('builder',         'Builds new hulls'),
  ('yard',            'Repair, restoration, refit, storage (see migration 5)'),
  ('marina',          'Slips, moorings, storage, services'),
  ('yacht_club',      'Club: membership, racing, burgee'),
  ('broker',          'Individual yacht broker'),
  ('brokerage',       'Brokerage firm'),
  ('surveyor',        'Marine surveyor'),
  ('sailmaker',       'Sailmaker'),
  ('spar_maker',      'Spars and rigging maker'),
  ('museum',          'Museum or archive'),
  ('association',     'Owners'' / class association'),
  ('refit_yard',      'Older name for yard (kept: used in early claims)');

-- party_role claims must use a known role
CREATE FUNCTION core.check_party_role() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.attribute = 'party_role' AND NOT EXISTS (SELECT 1 FROM ref.party_role r WHERE r.role = NEW.value #>> '{}') THEN
    RAISE EXCEPTION 'party_role must be one of ref.party_role (got %)', NEW.value #>> '{}';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER claim_party_role BEFORE INSERT ON core.claim
  FOR EACH ROW EXECUTE FUNCTION core.check_party_role();

-- New facts for marinas and clubs
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('slips',     '{party}', 'number', 'slips',    false, 'Marina: number of slips'),
  ('moorings',  '{party}', 'number', 'moorings', false, 'Marina / club: number of moorings')
ON CONFLICT (attribute) DO NOTHING;

-- helper: does a party currently hold a role?
CREATE FUNCTION gold.has_role(p_entity uuid, p_role text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM gold.claim_current c
                  WHERE c.entity_id = p_entity AND c.attribute = 'party_role' AND c.value_text = p_role)
$$;

-- ===========================================================================
-- 2. Boat-world "lookup tables" (views)
-- ===========================================================================
CREATE VIEW gold.naval_architect AS
SELECT p.entity_id, p.name, p.kind, p.born_on, p.died_on, p.founded_on, p.closed_on, p.location, p.website,
       (SELECT string_agg(a.alias::text, '; ' ORDER BY a.alias) FROM ref.name_alias a
         WHERE a.kind = 'designer' AND p.name = ANY (a.canonical) AND a.alias <> p.name) AS aliases,
       (SELECT count(*) FROM gold.relationship_current r
         WHERE r.from_entity = p.entity_id AND r.rel_type = 'designed') AS designs
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'naval_architect')
    OR EXISTS (SELECT 1 FROM gold.relationship_current r WHERE r.from_entity = p.entity_id AND r.rel_type = 'designed');

CREATE VIEW gold.builder AS
SELECT p.entity_id, p.name, p.kind, p.founded_on, p.closed_on, p.location, p.website,
       (SELECT string_agg(a.alias::text, '; ' ORDER BY a.alias) FROM ref.name_alias a
         WHERE a.kind = 'builder' AND p.name = ANY (a.canonical) AND a.alias <> p.name) AS aliases,
       (SELECT count(*) FROM gold.relationship_current r
         WHERE r.to_entity = p.entity_id AND r.rel_type IN ('hull_built_by','hull_completed_by')) AS hulls_built,
       (SELECT count(*) FROM gold.relationship_current r
         WHERE r.to_entity = p.entity_id AND r.rel_type = 'built_by') AS designs_built
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'builder')
    OR EXISTS (SELECT 1 FROM gold.relationship_current r
                WHERE r.to_entity = p.entity_id AND r.rel_type IN ('hull_built_by','hull_completed_by','built_by'));

CREATE VIEW gold.yacht_club AS
SELECT p.entity_id, p.name, p.founded_on, p.location, p.website,
       (SELECT max(c.value_num) FROM gold.claim_current c WHERE c.entity_id = p.entity_id AND c.attribute = 'moorings') AS moorings,
       (SELECT count(*) FROM gold.relationship_current r
         WHERE r.to_entity = p.entity_id AND r.rel_type = 'member_of') AS members_on_file   -- hulls/parties, never owner names
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'yacht_club');

CREATE VIEW gold.marina AS
SELECT p.entity_id, p.name, p.location, p.website,
       (SELECT max(c.value_num) FROM gold.claim_current c WHERE c.entity_id = p.entity_id AND c.attribute = 'slips')    AS slips,
       (SELECT max(c.value_num) FROM gold.claim_current c WHERE c.entity_id = p.entity_id AND c.attribute = 'moorings') AS moorings,
       (SELECT string_agg(DISTINCT c.value_text, ', ') FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'storage_type_offered') AS storage_offered
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'marina');
-- gold.yard already exists (migration 5).

-- ===========================================================================
-- 3. Business tables: schema `member` (our own records; plain relational)
--    NO card numbers, bank details or other financial data, ever. Stripe holds them.
-- ===========================================================================
CREATE SCHEMA IF NOT EXISTS member;

-- digits that look like a card number (13-19 in a row, spaces/dashes allowed) are refused in free text
CREATE FUNCTION member.no_card_digits(t text) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
  SELECT t IS NULL OR regexp_replace(t, '[ -]', '', 'g') !~ '[0-9]{13,19}'
$$;

-- Anyone who buys from us. A one-time Pedigree Search needs only an email (no sign-up).
CREATE TABLE member.customer (
    customer_id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email               citext NOT NULL UNIQUE CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
    name                text CHECK (member.no_card_digits(name)),
    has_account         boolean NOT NULL DEFAULT false,      -- false = guest (Pedigree Search only)
    stripe_customer_id  text UNIQUE CHECK (stripe_customer_id ~ '^cus_[A-Za-z0-9]+$'),
    created_at          timestamptz NOT NULL DEFAULT now()
);

-- One-time purchases (decision 44: Pedigree Search). Money is numeric (exact), never float.
CREATE TABLE member.purchase (
    purchase_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id   uuid NOT NULL REFERENCES member.customer,
    product       text NOT NULL CHECK (product IN ('pedigree_search')),
    hull_id       uuid REFERENCES core.entity(entity_id),     -- the boat, once matched
    boat_query    text CHECK (member.no_card_digits(boat_query)),  -- what the buyer typed ("B-40 hull 87")
    amount        numeric(10,2) NOT NULL CHECK (amount >= 0),
    currency      char(3) NOT NULL DEFAULT 'USD',
    status        text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','delivered','refunded','failed')),
    created_at    timestamptz NOT NULL DEFAULT now(),
    paid_at       timestamptz,
    delivered_at  timestamptz
);

-- Ongoing subscriptions (decision 44: Tracking)
CREATE TABLE member.subscription (
    subscription_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id             uuid NOT NULL REFERENCES member.customer,
    plan                    text NOT NULL CHECK (plan IN ('tracking')),
    status                  text NOT NULL DEFAULT 'active' CHECK (status IN ('trialing','active','past_due','canceled')),
    started_on              date NOT NULL DEFAULT current_date,
    ended_on                date CHECK (ended_on IS NULL OR ended_on >= started_on),
    stripe_subscription_id  text UNIQUE CHECK (stripe_subscription_id ~ '^sub_[A-Za-z0-9]+$')
);

-- What a subscriber tracks: a hull, design, designer, builder or class/model (MEMBER_FLOWS §4)
CREATE TABLE member.watch (
    watch_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    subscription_id  bigint NOT NULL REFERENCES member.subscription ON DELETE CASCADE,
    follow_type      text NOT NULL CHECK (follow_type IN ('hull','design','designer','builder','class')),
    entity_id        uuid REFERENCES core.entity(entity_id),
    class_name       text,                                   -- e.g. 'Bermuda 40' when no entity yet
    created_at       timestamptz NOT NULL DEFAULT now(),
    CHECK (entity_id IS NOT NULL OR class_name IS NOT NULL)
);

-- The "credit processing stub": references to Stripe objects only. No amounts typed by hand, no card data.
CREATE TABLE member.payment_ref (
    payment_ref_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id      uuid NOT NULL REFERENCES member.customer,
    purchase_id      bigint REFERENCES member.purchase,
    subscription_id  bigint REFERENCES member.subscription,
    provider         text NOT NULL DEFAULT 'stripe' CHECK (provider IN ('stripe')),
    kind             text NOT NULL CHECK (kind IN ('checkout_session','payment_intent','invoice','refund')),
    provider_ref     text NOT NULL UNIQUE CHECK (provider_ref ~ '^(cs|pi|in|re)_[A-Za-z0-9_]+$'),  -- Stripe ID shape
    status           text NOT NULL,                          -- as Stripe reports it
    amount           numeric(10,2),                          -- copied from Stripe's record, for reconciliation
    currency         char(3),
    created_at       timestamptz NOT NULL DEFAULT now(),
    CHECK (purchase_id IS NOT NULL OR subscription_id IS NOT NULL)
);

COMMENT ON SCHEMA member IS 'Our customers and their purchases/subscriptions. PII: keep apart from boat data; never in gold views. No financial data (Stripe holds it).';
