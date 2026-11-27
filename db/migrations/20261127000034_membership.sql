-- The Nala Project: migration 34 — membership and paid access (business/MEMBERSHIP.md v0.1; BJ Nov 27, 2026).
-- Extends migration 12's `member` schema (customer, purchase, subscription, watch, payment_ref). Still NO card or bank data:
-- Stripe holds it; we keep only Stripe's ids. Member records stay apart from boat data and never appear in gold views.

-- 1. Sign-in: the managed sign-in service's id for the member (no passwords stored here; decision open for BJ)
ALTER TABLE member.customer
    ADD COLUMN signin_subject text UNIQUE,                                  -- the sign-in service's member id
    ADD COLUMN email_verified boolean NOT NULL DEFAULT false,
    ADD COLUMN status         text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','closed')),
    ADD COLUMN display_name   text CHECK (member.no_card_digits(display_name));

-- 2. What we sell. Prices live in Stripe (stripe_price_id); this says what each product grants.
CREATE TABLE member.product (
    product          text PRIMARY KEY,
    title            text NOT NULL,
    kind             text NOT NULL CHECK (kind IN ('one_time','subscription','free')),
    dossier_credits  int NOT NULL DEFAULT 0 CHECK (dossier_credits >= 0),
    owner_access     boolean NOT NULL DEFAULT false,   -- full class data incl. maintenance aggregates for the owner's class
    stripe_price_id  text UNIQUE CHECK (stripe_price_id ~ '^price_[A-Za-z0-9]+$'),  -- filled in once BJ creates the prices
    active           boolean NOT NULL DEFAULT true,
    note             text
);
INSERT INTO member.product (product, title, kind, dossier_credits, owner_access, note) VALUES
  ('member',          'Free membership',          'free',         0, false, 'Class Profiles, architect profiles, general fleet facts'),
  ('pedigree_search', 'Pedigree Search (one boat)', 'one_time',   1, false, 'decision 44: one boat, guest checkout allowed'),
  ('dossier_1',       'Hull Dossier, 1 boat',     'one_time',     1, false, 'credit used when the member picks the boat'),
  ('dossier_3',       'Hull Dossier, 3-pack',     'one_time',     3, false, NULL),
  ('owner',           'Owner membership',         'subscription', 0, true,  'BJ: about $3 a month; class data incl. maintenance aggregates'),
  ('tracking',        'Tracking subscription',    'subscription', 0, false, 'decision 44: follow designs, designers, classes');

-- purchases and subscriptions now point at the product list
ALTER TABLE member.purchase DROP CONSTRAINT purchase_product_check;
ALTER TABLE member.purchase ADD CONSTRAINT purchase_product_fk FOREIGN KEY (product) REFERENCES member.product;
ALTER TABLE member.subscription DROP CONSTRAINT subscription_plan_check;
ALTER TABLE member.subscription ADD CONSTRAINT subscription_plan_fk FOREIGN KEY (plan) REFERENCES member.product;

-- 3. What a member may open: dossier credits, unlocked dossiers, owner access to a class
CREATE TABLE member.entitlement (
    entitlement_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id      uuid NOT NULL REFERENCES member.customer,
    kind             text NOT NULL CHECK (kind IN ('dossier_credit','dossier_unlocked','owner_class_access')),
    hull_id          uuid REFERENCES core.entity(entity_id),     -- dossier_unlocked: the boat
    design_id        uuid REFERENCES core.entity(entity_id),     -- owner_class_access: the class
    credits          int CHECK (credits >= 0),                   -- dossier_credit: credits left
    purchase_id      bigint REFERENCES member.purchase,
    subscription_id  bigint REFERENCES member.subscription,
    granted_at       timestamptz NOT NULL DEFAULT now(),
    valid_until      timestamptz,                                -- NULL = for good (bought dossiers are kept)
    CHECK (kind <> 'dossier_unlocked' OR hull_id IS NOT NULL),
    CHECK (kind <> 'owner_class_access' OR design_id IS NOT NULL),
    CHECK (kind <> 'dossier_credit' OR credits IS NOT NULL)
);
CREATE UNIQUE INDEX entitlement_one_unlock ON member.entitlement (customer_id, hull_id) WHERE kind = 'dossier_unlocked';

-- Spend one credit on a boat (or do nothing if it is already unlocked). Returns false when no credit is left.
CREATE FUNCTION member.unlock_dossier(p_customer uuid, p_hull uuid) RETURNS boolean LANGUAGE plpgsql AS $$
DECLARE c bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM member.entitlement WHERE customer_id = p_customer AND hull_id = p_hull AND kind = 'dossier_unlocked') THEN
    RETURN true;
  END IF;
  SELECT entitlement_id INTO c FROM member.entitlement
   WHERE customer_id = p_customer AND kind = 'dossier_credit' AND credits > 0 AND (valid_until IS NULL OR valid_until > now())
   ORDER BY granted_at LIMIT 1 FOR UPDATE;
  IF c IS NULL THEN RETURN false; END IF;
  UPDATE member.entitlement SET credits = credits - 1 WHERE entitlement_id = c;
  INSERT INTO member.entitlement (customer_id, kind, hull_id, purchase_id)
  SELECT p_customer, 'dossier_unlocked', p_hull, purchase_id FROM member.entitlement WHERE entitlement_id = c;
  RETURN true;
END $$;

-- 4. Owners and their boats (owner identity never shown on a boat's pages unless the owner chooses; MEMBER_FLOWS §6)
CREATE TABLE member.owned_boat (
    owned_boat_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id    uuid NOT NULL REFERENCES member.customer,
    hull_id        uuid NOT NULL REFERENCES core.entity(entity_id),
    verification   text NOT NULL DEFAULT 'owner_says' CHECK (verification IN ('owner_says','document_checked')),
    show_as_owner  boolean NOT NULL DEFAULT false,
    added_at       timestamptz NOT NULL DEFAULT now(),
    ended_at       timestamptz,
    UNIQUE (customer_id, hull_id)
);

-- 5. Give-to-get: an owner's maintenance / job reports (N10, N12). The reports' own tables come with N12.
CREATE TABLE member.contribution (
    contribution_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id      uuid NOT NULL REFERENCES member.customer,
    hull_id          uuid REFERENCES core.entity(entity_id),
    kind             text NOT NULL CHECK (kind IN ('maintenance','job_report','history','photo')),
    sharing          text NOT NULL DEFAULT 'private' CHECK (sharing IN ('private','anonymous_benchmarks','show_on_dossier')),
    verified         boolean NOT NULL DEFAULT false,              -- invoice / work order checked (N12 rule)
    added_at         timestamptz NOT NULL DEFAULT now()
);

-- 6. Who opened what (and every staff look at a private entry)
CREATE TABLE member.access_log (
    access_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id  uuid REFERENCES member.customer,
    staff        text,                                            -- set when a curator looks at private member data
    action       text NOT NULL CHECK (action IN ('view_dossier','view_class','unlock','download_pdf','staff_view')),
    hull_id      uuid,
    design_id    uuid,
    at           timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX access_log_customer ON member.access_log (customer_id, at DESC);

-- 7. Stripe webhook events: each event handled once; only signature-checked events may grant anything
CREATE TABLE member.stripe_event (
    event_id      text PRIMARY KEY CHECK (event_id ~ '^evt_[A-Za-z0-9]+$'),
    type          text NOT NULL,
    verified      boolean NOT NULL,
    received_at   timestamptz NOT NULL DEFAULT now(),
    processed_at  timestamptz,
    note          text
);
ALTER TABLE member.payment_ref DROP CONSTRAINT payment_ref_provider_ref_check;
ALTER TABLE member.payment_ref ADD CONSTRAINT payment_ref_provider_ref_check CHECK (provider_ref ~ '^(cs|pi|in|re|sub)_[A-Za-z0-9_]+$');

COMMENT ON TABLE member.product IS 'What Nala sells and what each product grants; prices are set in Stripe';
COMMENT ON TABLE member.entitlement IS 'Dossier credits, unlocked dossiers (kept for good), owner access to a class';
