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
    kind             text NOT NULL CHECK (kind IN ('dossier_credit','dossier_unlocked','owner_class_access','benchmarks_all_classes')),
    source           text NOT NULL DEFAULT 'purchase' CHECK (source IN ('purchase','subscription','reward','staff')),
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

-- Sparse-dossier guard (BJ Nov 27): never charge for a dossier with too little on file.
-- The dossier's sections, filled or not, computed from the database (the dossier page's meter uses the same function).
CREATE FUNCTION gold.dossier_sections(p_hull uuid) RETURNS TABLE (section text, filled boolean) LANGUAGE sql STABLE AS $$
  WITH c AS (SELECT attribute FROM core.claim WHERE entity_id = p_hull AND recorded_to IS NULL AND status IN ('accepted','proposed','disputed')),
       d AS (SELECT to_entity AS id FROM core.relationship WHERE from_entity = p_hull AND rel_type = 'instance_of_design'
               AND recorded_to IS NULL AND status <> 'rejected'),
       who AS (SELECT r.from_entity AS id FROM core.relationship r JOIN d ON r.to_entity = d.id
               WHERE r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status <> 'rejected')
  SELECT * FROM (VALUES
    ('Images', EXISTS (SELECT 1 FROM bronze.image i WHERE i.status = 'accepted'
                        AND (i.design_id IN (SELECT id FROM d) OR i.party_id IN (SELECT id FROM who)))),
    ('Lineage', EXISTS (SELECT 1 FROM who) OR EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = p_hull
                        AND rel_type = 'hull_built_by' AND recorded_to IS NULL AND status <> 'rejected')),
    ('Specifications', (SELECT count(DISTINCT attribute) FROM c WHERE attribute IN ('year_built','loa_ft','lwl_ft','beam_ft',
                        'draft_max_ft','displacement_lb','ballast_lb','sail_area_sqft','hull_material')) >= 5),
    ('Survival status', coalesce((SELECT survival <> 'Unknown' FROM gold.hull_survival WHERE hull_id = p_hull), false)),
    ('Registry record', EXISTS (SELECT 1 FROM c WHERE attribute IN ('uscg_status','registration','hailing_port'))),
    ('Sister ships', (SELECT count(*) FROM core.relationship r JOIN d ON r.to_entity = d.id WHERE r.rel_type = 'instance_of_design'
                        AND r.recorded_to IS NULL AND r.status <> 'rejected') > 1),
    ('Price history', EXISTS (SELECT 1 FROM gold.price_point WHERE hull_id = p_hull)),
    ('Equipment', EXISTS (SELECT 1 FROM c WHERE attribute = 'gear')),
    ('Hull number / HIN', EXISTS (SELECT 1 FROM c WHERE attribute IN ('hull_no','hin'))),
    ('Races and regattas', false),
    ('Ownership turnover', false),
    ('Refit and yard history', false)
  ) AS t(section, filled)
$$;

CREATE FUNCTION gold.dossier_completeness(p_hull uuid) RETURNS int LANGUAGE sql STABLE AS $$
  SELECT (100 * count(*) FILTER (WHERE filled) / count(*))::int FROM gold.dossier_sections(p_hull)
$$;

-- The minimum a dossier must reach before anyone pays for it (editable by BJ)
CREATE TABLE member.setting (name text PRIMARY KEY, value numeric NOT NULL, note text NOT NULL);
INSERT INTO member.setting VALUES ('min_dossier_pct', 40, 'a dossier below this % complete cannot be bought or take a credit');

-- Spend one credit on a boat. Returns what happened:
--   'unlocked' | 'already_unlocked' | 'too_sparse' (no credit used) | 'no_credit'
CREATE FUNCTION member.unlock_dossier(p_customer uuid, p_hull uuid) RETURNS text LANGUAGE plpgsql AS $$
DECLARE c bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM member.entitlement WHERE customer_id = p_customer AND hull_id = p_hull AND kind = 'dossier_unlocked') THEN
    RETURN 'already_unlocked';
  END IF;
  IF gold.dossier_completeness(p_hull) < (SELECT value FROM member.setting WHERE name = 'min_dossier_pct') THEN
    INSERT INTO member.access_log (customer_id, action, hull_id) VALUES (p_customer, 'unlock', p_hull);
    RETURN 'too_sparse';
  END IF;
  SELECT entitlement_id INTO c FROM member.entitlement
   WHERE customer_id = p_customer AND kind = 'dossier_credit' AND credits > 0 AND (valid_until IS NULL OR valid_until > now())
   ORDER BY granted_at LIMIT 1 FOR UPDATE;
  IF c IS NULL THEN RETURN 'no_credit'; END IF;
  UPDATE member.entitlement SET credits = credits - 1 WHERE entitlement_id = c;
  INSERT INTO member.entitlement (customer_id, kind, hull_id, purchase_id, source)
  SELECT p_customer, 'dossier_unlocked', p_hull, purchase_id, source FROM member.entitlement WHERE entitlement_id = c;
  INSERT INTO member.access_log (customer_id, action, hull_id) VALUES (p_customer, 'unlock', p_hull);
  RETURN 'unlocked';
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

-- 5b. Give-to-get rewards (BJ Nov 27: recommendations 1, 2 and 4). Only VERIFIED reports the owner chose to share count.
--   1. benchmarks_all_classes: yard and job-cost figures for every class, from the first shared verified report
--   2. dossier credits: one free credit for every `per_credit` shared verified reports
--   4. owner-verified history: the boat's dossier says so, when the owner's ownership is document-checked and they chose
--      to show verified records on it (the owner is never named)
CREATE TABLE member.reward_rule (
    rule       text PRIMARY KEY,
    threshold  int NOT NULL CHECK (threshold > 0),
    note       text NOT NULL
);
INSERT INTO member.reward_rule VALUES
  ('benchmarks_all_classes', 1, 'shared verified reports needed to open cost figures for every class'),
  ('dossier_credit',         3, 'shared verified reports per free dossier credit');

CREATE FUNCTION member.apply_rewards(p_customer uuid) RETURNS void LANGUAGE plpgsql AS $$
DECLARE shared int; earned int; given int;
BEGIN
  SELECT count(*) INTO shared FROM member.contribution
   WHERE customer_id = p_customer AND verified AND sharing <> 'private';
  IF shared >= (SELECT threshold FROM member.reward_rule WHERE rule = 'benchmarks_all_classes')
     AND NOT EXISTS (SELECT 1 FROM member.entitlement WHERE customer_id = p_customer AND kind = 'benchmarks_all_classes') THEN
    INSERT INTO member.entitlement (customer_id, kind, source) VALUES (p_customer, 'benchmarks_all_classes', 'reward');
  END IF;
  earned := shared / (SELECT threshold FROM member.reward_rule WHERE rule = 'dossier_credit');
  SELECT count(*) INTO given FROM member.entitlement WHERE customer_id = p_customer AND kind = 'dossier_credit' AND source = 'reward';
  IF earned > given THEN
    INSERT INTO member.entitlement (customer_id, kind, credits, source)
    SELECT p_customer, 'dossier_credit', 1, 'reward' FROM generate_series(1, earned - given);
  END IF;
END $$;

CREATE FUNCTION member.contribution_rewards() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN PERFORM member.apply_rewards(NEW.customer_id); RETURN NEW; END $$;
CREATE TRIGGER contribution_rewards AFTER INSERT OR UPDATE OF verified, sharing ON member.contribution
  FOR EACH ROW EXECUTE FUNCTION member.contribution_rewards();

-- Reward 4, for the dossier: yes/no only, never who
CREATE FUNCTION member.owner_verified_history(p_hull uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM member.owned_boat o JOIN member.contribution c ON c.customer_id = o.customer_id AND c.hull_id = o.hull_id
                  WHERE o.hull_id = p_hull AND o.ended_at IS NULL AND o.verification = 'document_checked'
                    AND c.verified AND c.sharing = 'show_on_dossier')
$$;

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
