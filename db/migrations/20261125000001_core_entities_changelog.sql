-- The Nala Project: migration 1 — schemas, entity registry, append-only change log
-- Decision 25: write model = append-only, bitemporal log + claims; read model = gold views.
-- sqlx-migrate compatible file name. PostgreSQL 16 (Azure Flexible Server).

CREATE EXTENSION IF NOT EXISTS pgcrypto;     -- gen_random_uuid()
CREATE EXTENSION IF NOT EXISTS btree_gist;   -- '=' on uuid/text inside GiST exclusion constraints
CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS pg_trgm;      -- fuzzy hull/party names (entity resolution)
CREATE EXTENSION IF NOT EXISTS fuzzystrmatch;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS vector;       -- pgvector (documents, media) — used in a later migration

CREATE SCHEMA IF NOT EXISTS ref;     -- reference data and policies (curated by Bernard)
CREATE SCHEMA IF NOT EXISTS bronze;  -- raw-source metadata (the raw files live in Azure Blob "bronze")
CREATE SCHEMA IF NOT EXISTS core;    -- write model: entities, change log, claims, relationships
CREATE SCHEMA IF NOT EXISTS gold;    -- read model: ER-style views/projections for apps

-- ---------------------------------------------------------------------------
-- Entity registry: identity only. Facts about an entity are claims (migration 2).
-- ---------------------------------------------------------------------------
CREATE TABLE core.entity (
    entity_id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type  text NOT NULL CHECK (entity_type IN
                   ('hull','design','party','listing','regatta','event','archive','media_asset','document')),
    label        text NOT NULL,                 -- human-friendly handle, e.g. 'ANNA (Lyman-Morse 2018)'
    created_at   timestamptz NOT NULL DEFAULT now(),
    created_by   text NOT NULL DEFAULT current_user,
    merged_into  uuid REFERENCES core.entity(entity_id),  -- entity resolution: duplicate -> survivor
    merged_at    timestamptz,
    CHECK (merged_into IS NULL OR merged_into <> entity_id)
);
CREATE INDEX entity_type_idx  ON core.entity (entity_type);
CREATE INDEX entity_label_trgm ON core.entity USING gin (label gin_trgm_ops);

-- ---------------------------------------------------------------------------
-- Change log: every event that happens or is recorded, append-only ("the redo log").
-- ---------------------------------------------------------------------------
CREATE TABLE core.change_log (
    log_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recorded_at    timestamptz NOT NULL DEFAULT clock_timestamp(),  -- when WE recorded it
    occurred_on    date,                                            -- when it happened in the world (if known)
    event_type     text NOT NULL,      -- 'source_captured','claim_proposed','claim_decided','hull_launched',
                                       -- 'listing_price_changed','entities_merged','model_admitted', ...
    entity_id      uuid REFERENCES core.entity(entity_id),
    actor          text NOT NULL DEFAULT current_user,   -- 'collector','extractor','matcher','curator:bernard', ...
    actor_kind     text NOT NULL DEFAULT 'system' CHECK (actor_kind IN ('agent','curator','system','owner','member')),
    source_id      bigint,                                 -- FK added in migration 3 (bronze.source)
    payload        jsonb NOT NULL DEFAULT '{}'::jsonb,
    correlation_id uuid                                     -- groups events from one pipeline run / decision
);
CREATE INDEX change_log_entity_idx ON core.change_log (entity_id, recorded_at);
CREATE INDEX change_log_type_idx   ON core.change_log (event_type, recorded_at);

-- Append-only: no UPDATE, no DELETE, ever (corrections are new events).
CREATE FUNCTION core.forbid_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION '% on % is not allowed: append-only (decision 25)', TG_OP, TG_TABLE_NAME;
END $$;
CREATE TRIGGER change_log_append_only BEFORE UPDATE OR DELETE ON core.change_log
  FOR EACH ROW EXECUTE FUNCTION core.forbid_change();
CREATE TRIGGER change_log_no_truncate BEFORE TRUNCATE ON core.change_log
  FOR EACH STATEMENT EXECUTE FUNCTION core.forbid_change();

-- Log entity creation and merges automatically.
CREATE FUNCTION core.log_entity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO core.change_log (event_type, entity_id, payload)
    VALUES ('entity_created', NEW.entity_id, jsonb_build_object('type', NEW.entity_type, 'label', NEW.label));
  ELSIF NEW.merged_into IS DISTINCT FROM OLD.merged_into THEN
    INSERT INTO core.change_log (event_type, entity_id, payload)
    VALUES ('entities_merged', OLD.entity_id, jsonb_build_object('into', NEW.merged_into));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER entity_log AFTER INSERT OR UPDATE ON core.entity
  FOR EACH ROW EXECUTE FUNCTION core.log_entity();
