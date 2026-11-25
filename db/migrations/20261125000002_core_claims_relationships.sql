-- The Nala Project: migration 2 — attribute catalog, bitemporal claims, bitemporal relationships
-- A claim = one sourced assertion about one attribute of one entity, with:
--   valid time    (valid_period):  when it was true of the boat/person/firm
--   recorded time (recorded_from/recorded_to): when we believed it (recorded_to NULL = current belief)
-- Value columns are immutable; only the decision/retirement columns may change, and every change is logged.

-- ---------------------------------------------------------------------------
-- Attribute catalog: the controlled vocabulary claims must use (keeps "EAV" honest and typed).
-- ---------------------------------------------------------------------------
CREATE TABLE core.attribute_def (
    attribute     text PRIMARY KEY,
    entity_types  text[] NOT NULL,          -- which entity types may carry it
    datatype      text NOT NULL CHECK (datatype IN ('number','text','date','boolean','json')),
    unit          text,                     -- 'ft','lb','sq ft','hp','USD', ...
    multi_valued  boolean NOT NULL DEFAULT false,  -- true: several values may hold at once (aliases, former names)
    description   text
);

-- ---------------------------------------------------------------------------
-- Claims
-- ---------------------------------------------------------------------------
CREATE TABLE core.claim (
    claim_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entity_id       uuid NOT NULL REFERENCES core.entity(entity_id),
    attribute       text NOT NULL REFERENCES core.attribute_def(attribute),
    value           jsonb NOT NULL,
    value_text      text    GENERATED ALWAYS AS (value #>> '{}') STORED,
    value_num       numeric GENERATED ALWAYS AS (CASE WHEN jsonb_typeof(value) = 'number'
                                                      THEN (value #>> '{}')::numeric END) STORED,
    valid_period    daterange NOT NULL DEFAULT daterange(NULL, NULL),   -- '(,)' = timeless / always
    recorded_from   timestamptz NOT NULL DEFAULT clock_timestamp(),
    recorded_to     timestamptz,                                         -- NULL = still believed
    source_id       bigint,                    -- FK in migration 3
    locator         text,                      -- 'line 37164', 'p. 12', 't=00:01:17', 'fig. 3'
    evidence_type   text NOT NULL DEFAULT 'text' CHECK (evidence_type IN
                      ('text','video','photo','plan','brochure','registry','survey','physical_inspection','owner_statement','computed')),
    basis           text CHECK (basis IN ('designed','as_built','measured','after_refit','broker_claimed','class_proxy','curator_observed','registry')),
    asserted_by     text NOT NULL DEFAULT current_user,     -- 'extractor:v1', 'curator:bernard', ...
    asserted_kind   text NOT NULL DEFAULT 'agent' CHECK (asserted_kind IN ('agent','curator','owner','member','system')),
    confidence      text NOT NULL DEFAULT 'single_source' CHECK (confidence IN
                      ('proxy','broker_claimed','single_source','curator_observed','multi_source','confirmed')),
    status          text NOT NULL DEFAULT 'proposed' CHECK (status IN
                      ('proposed','accepted','rejected','disputed','superseded')),
    decided_by      text,
    decided_at      timestamptz,
    decision_reason text,
    accepted_at     timestamptz,                            -- first time it became accepted (never overwritten)
    multi_valued    boolean NOT NULL DEFAULT false,         -- copied from attribute_def by trigger
    note            text,
    CHECK (recorded_to IS NULL OR recorded_to >= recorded_from),
    CHECK (NOT isempty(valid_period)),
    -- Only ONE accepted, currently-believed value per entity+attribute for any moment in valid time:
    EXCLUDE USING gist (entity_id WITH =, attribute WITH =, valid_period WITH &&)
      WHERE (status = 'accepted' AND recorded_to IS NULL AND NOT multi_valued)
);
CREATE INDEX claim_entity_attr_idx ON core.claim (entity_id, attribute) WHERE recorded_to IS NULL;
CREATE INDEX claim_status_idx      ON core.claim (status) WHERE recorded_to IS NULL;
CREATE INDEX claim_value_trgm      ON core.claim USING gin (value_text gin_trgm_ops);

-- Validate attribute/datatype and log proposals.
CREATE FUNCTION core.claim_before_insert() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE d core.attribute_def; et text;
BEGIN
  SELECT * INTO d FROM core.attribute_def WHERE attribute = NEW.attribute;
  SELECT entity_type INTO et FROM core.entity WHERE entity_id = NEW.entity_id;
  IF NOT (et = ANY (d.entity_types)) THEN
    RAISE EXCEPTION 'attribute % does not apply to entity type %', NEW.attribute, et;
  END IF;
  IF d.datatype = 'number'  AND jsonb_typeof(NEW.value) <> 'number'  THEN RAISE EXCEPTION '% must be a number', NEW.attribute; END IF;
  IF d.datatype = 'text'    AND jsonb_typeof(NEW.value) <> 'string'  THEN RAISE EXCEPTION '% must be text', NEW.attribute; END IF;
  IF d.datatype = 'boolean' AND jsonb_typeof(NEW.value) <> 'boolean' THEN RAISE EXCEPTION '% must be boolean', NEW.attribute; END IF;
  IF d.datatype = 'date' THEN
    PERFORM (NEW.value #>> '{}')::date;   -- raises if not a valid date
  END IF;
  NEW.multi_valued := d.multi_valued;
  RETURN NEW;
END $$;
CREATE TRIGGER claim_validate BEFORE INSERT ON core.claim
  FOR EACH ROW EXECUTE FUNCTION core.claim_before_insert();

CREATE FUNCTION core.claim_after_insert() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO core.change_log (event_type, entity_id, actor, actor_kind, source_id, payload)
  VALUES ('claim_proposed', NEW.entity_id, NEW.asserted_by,
          CASE NEW.asserted_kind WHEN 'curator' THEN 'curator' WHEN 'owner' THEN 'owner'
                                 WHEN 'member' THEN 'member' WHEN 'system' THEN 'system' ELSE 'agent' END,
          NEW.source_id,
          jsonb_build_object('claim_id', NEW.claim_id, 'attribute', NEW.attribute, 'value', NEW.value,
                             'valid', NEW.valid_period::text, 'status', NEW.status, 'confidence', NEW.confidence));
  RETURN NEW;
END $$;
CREATE TRIGGER claim_log_insert AFTER INSERT ON core.claim
  FOR EACH ROW EXECUTE FUNCTION core.claim_after_insert();

-- Value columns are immutable; recorded_to can only be set once; every decision is logged.
CREATE FUNCTION core.claim_before_update() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.entity_id, NEW.attribute, NEW.value, NEW.valid_period, NEW.recorded_from, NEW.source_id,
      NEW.locator, NEW.evidence_type, NEW.basis, NEW.asserted_by, NEW.asserted_kind, NEW.multi_valued)
     IS DISTINCT FROM
     (OLD.entity_id, OLD.attribute, OLD.value, OLD.valid_period, OLD.recorded_from, OLD.source_id,
      OLD.locator, OLD.evidence_type, OLD.basis, OLD.asserted_by, OLD.asserted_kind, OLD.multi_valued) THEN
    RAISE EXCEPTION 'claim % is immutable: insert a new claim instead (decision 25)', OLD.claim_id;
  END IF;
  IF OLD.accepted_at IS NOT NULL AND NEW.accepted_at IS DISTINCT FROM OLD.accepted_at THEN
    RAISE EXCEPTION 'claim %: accepted_at cannot change once set', OLD.claim_id;
  END IF;
  IF OLD.recorded_to IS NOT NULL THEN
    RAISE EXCEPTION 'claim % is retired (recorded_to set); it cannot change', OLD.claim_id;
  END IF;
  INSERT INTO core.change_log (event_type, entity_id, actor, actor_kind, payload)
  VALUES (CASE WHEN NEW.recorded_to IS NOT NULL THEN 'claim_retired' ELSE 'claim_decided' END,
          NEW.entity_id, COALESCE(NEW.decided_by, current_user),
          CASE WHEN NEW.decided_by LIKE 'curator:%' THEN 'curator' ELSE 'system' END,
          jsonb_build_object('claim_id', NEW.claim_id, 'attribute', NEW.attribute,
                             'from_status', OLD.status, 'to_status', NEW.status, 'reason', NEW.decision_reason));
  RETURN NEW;
END $$;
CREATE TRIGGER claim_guard BEFORE UPDATE ON core.claim
  FOR EACH ROW EXECUTE FUNCTION core.claim_before_update();
CREATE TRIGGER claim_no_delete BEFORE DELETE ON core.claim
  FOR EACH ROW EXECUTE FUNCTION core.forbid_change();

-- Curator decision helper: accepting a claim retires any currently accepted claim it overlaps.
CREATE FUNCTION core.decide_claim(p_claim_id bigint, p_status text, p_by text, p_reason text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE c core.claim;
BEGIN
  SELECT * INTO c FROM core.claim WHERE claim_id = p_claim_id FOR UPDATE;
  IF c.claim_id IS NULL THEN RAISE EXCEPTION 'claim % not found', p_claim_id; END IF;
  IF p_status = 'accepted' AND NOT c.multi_valued THEN
    UPDATE core.claim
       SET status = 'superseded', recorded_to = clock_timestamp(),
           decided_by = p_by, decided_at = clock_timestamp(),
           decision_reason = format('superseded by claim %s', p_claim_id)
     WHERE entity_id = c.entity_id AND attribute = c.attribute AND claim_id <> c.claim_id
       AND status = 'accepted' AND recorded_to IS NULL AND valid_period && c.valid_period;
  END IF;
  UPDATE core.claim
     SET status = p_status, decided_by = p_by, decided_at = clock_timestamp(), decision_reason = p_reason,
         accepted_at = CASE WHEN p_status = 'accepted' THEN COALESCE(accepted_at, clock_timestamp()) ELSE accepted_at END
   WHERE claim_id = p_claim_id;
END $$;

-- Bitemporal query: what did we believe at time T about the world on date D?
CREATE FUNCTION core.claims_as_of(p_recorded timestamptz, p_valid date DEFAULT current_date)
RETURNS SETOF core.claim LANGUAGE sql STABLE AS $$
  SELECT * FROM core.claim
   WHERE accepted_at IS NOT NULL
     AND accepted_at <= p_recorded                       -- we had accepted it by then
     AND (recorded_to IS NULL OR recorded_to > p_recorded) -- and had not yet retired it
     AND valid_period @> p_valid;
$$;

-- ---------------------------------------------------------------------------
-- Relationships (graph edges), also bitemporal and decided by the curator
-- ---------------------------------------------------------------------------
CREATE TABLE core.relationship (
    rel_id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    from_entity     uuid NOT NULL REFERENCES core.entity(entity_id),
    to_entity       uuid NOT NULL REFERENCES core.entity(entity_id),
    rel_type        text NOT NULL CHECK (rel_type IN (
                      'worked_at','apprenticed_under','principal_of','founded','partner_of','family_of',
                      'successor_of','acquired','renamed_to','member_of',
                      'designed','derived_from','instance_of_design','built_by','hull_built_by','refit_by',
                      'listing_of','listed_by','sold_through','archived_at','raced_in','same_as_candidate')),
    role            text,                       -- 'lead','co','team','interior','chief designer','broker', ...
    valid_period    daterange NOT NULL DEFAULT daterange(NULL, NULL),
    recorded_from   timestamptz NOT NULL DEFAULT clock_timestamp(),
    recorded_to     timestamptz,
    source_id       bigint,
    locator         text,
    asserted_by     text NOT NULL DEFAULT current_user,
    asserted_kind   text NOT NULL DEFAULT 'agent' CHECK (asserted_kind IN ('agent','curator','owner','member','system')),
    confidence      text NOT NULL DEFAULT 'single_source' CHECK (confidence IN
                      ('proxy','broker_claimed','single_source','curator_observed','multi_source','confirmed')),
    status          text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','rejected','disputed','superseded')),
    decided_by      text,
    decided_at      timestamptz,
    decision_reason text,
    note            text,
    CHECK (from_entity <> to_entity),
    CHECK (NOT isempty(valid_period))
);
CREATE INDEX rel_from_idx ON core.relationship (from_entity, rel_type) WHERE recorded_to IS NULL;
CREATE INDEX rel_to_idx   ON core.relationship (to_entity, rel_type)   WHERE recorded_to IS NULL;

CREATE FUNCTION core.rel_log() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND (NEW.from_entity, NEW.to_entity, NEW.rel_type, NEW.role, NEW.valid_period, NEW.source_id)
                          IS DISTINCT FROM (OLD.from_entity, OLD.to_entity, OLD.rel_type, OLD.role, OLD.valid_period, OLD.source_id) THEN
    RAISE EXCEPTION 'relationship % is immutable: insert a new one', OLD.rel_id;
  END IF;
  INSERT INTO core.change_log (event_type, entity_id, actor, payload)
  VALUES (CASE TG_OP WHEN 'INSERT' THEN 'relationship_proposed' ELSE 'relationship_decided' END,
          NEW.from_entity, COALESCE(NEW.decided_by, NEW.asserted_by),
          jsonb_build_object('rel_id', NEW.rel_id, 'type', NEW.rel_type, 'to', NEW.to_entity,
                             'role', NEW.role, 'status', NEW.status));
  RETURN NEW;
END $$;
CREATE TRIGGER rel_log AFTER INSERT OR UPDATE ON core.relationship
  FOR EACH ROW EXECUTE FUNCTION core.rel_log();
CREATE TRIGGER rel_no_delete BEFORE DELETE ON core.relationship
  FOR EACH ROW EXECUTE FUNCTION core.forbid_change();
