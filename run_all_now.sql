DO $OUTER_BATCH$
BEGIN
  BEGIN
    EXECUTE $FILE_TAG_0$
-- ============================================================================
-- SCRIPT 01: SOURCE SCHEMA DISCOVERY & CONSTRAINT AUDIT
-- WHERE / WHEN: Run FIRST in pgAdmin 4 Query Tool (connected to 'postgres' as 'bjadmin')
-- WHAT IT DOES: Read-only diagnostic queries to confirm active DB/user, inventory all
--               source tables across your 7 schemas, and map PK/FK lineage.
-- ============================================================================

-- 1A. Confirm connected database, active role, and search_path
SELECT current_database() AS active_db,
       current_user       AS active_role,
       current_schemas(true) AS search_path;

-- 1B. Inventory all non-system tables and their owners
SELECT table_schema,
       table_name,
       tableowner
FROM pg_tables
WHERE schemaname NOT IN ('pg_catalog', 'information_schema')
ORDER BY table_schema, table_name;

-- 1C. Map Primary Keys, Unique Keys, and Foreign Key dependencies across schemas
SELECT tc.table_schema,
       tc.table_name,
       tc.constraint_type,
       kcu.column_name,
       ccu.table_schema AS foreign_table_schema,
       ccu.table_name   AS foreign_table_name,
       ccu.column_name  AS foreign_column_name
FROM information_schema.table_constraints AS tc
JOIN information_schema.key_column_usage AS kcu
  ON tc.constraint_name = kcu.constraint_name
 AND tc.table_schema    = kcu.table_schema
LEFT JOIN information_schema.constraint_column_usage AS ccu
  ON ccu.constraint_name = tc.constraint_name
 AND tc.constraint_type  = 'FOREIGN KEY'
WHERE tc.table_schema NOT IN ('pg_catalog', 'information_schema')
ORDER BY tc.table_schema, tc.table_name, tc.constraint_type;
$FILE_TAG_0$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/01_schema_discovery_and_audit.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_1$
-- ============================================================================
-- SCRIPT 02: TARGET ANALYTICS JSONB REPOSITORY & ORPHAN QUARANTINE DDL
-- WHERE / WHEN: Run SECOND in pgAdmin 4 Query Tool (one-time setup)
-- WHAT IT DOES: Creates the 'analytics' schema, 3 GIN-indexed JSONB document
--               collections (hull, design, party), and the orphan quarantine log.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS analytics;

-- 2A. Hull Dossier Document Repository (merges USCG + Broker + Claims + Care)
CREATE TABLE IF NOT EXISTS analytics.hull_dossier_doc (
    doc_id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    canonical_hull_key TEXT NOT NULL UNIQUE,   -- 'HIN:...', 'USCG:...', 'REG:...', or 'UUID:...'
    live_entity_id     UUID NOT NULL UNIQUE REFERENCES core.entity(entity_id),
    identity_tier      TEXT NOT NULL,          -- 'HIN' | 'OFFICIAL_NUM' | 'REGISTRY' | 'SYNTHETIC_UUID'
    completeness_pct   INT  NOT NULL,
    has_uscg           BOOLEAN NOT NULL DEFAULT false,
    has_broker         BOOLEAN NOT NULL DEFAULT false,
    doc                JSONB NOT NULL,
    etl_updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_hull_dossier_doc_gin
    ON analytics.hull_dossier_doc USING GIN (doc jsonb_path_ops);

-- 2B. Design / Class Document Repository
CREATE TABLE IF NOT EXISTS analytics.design_catalog_doc (
    doc_id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    canonical_key      TEXT NOT NULL UNIQUE,   -- 'DESIGN:hinckley-bermuda-40'
    live_entity_id     UUID NOT NULL UNIQUE REFERENCES core.entity(entity_id),
    design_label       TEXT NOT NULL,
    hulls_on_file      INT  NOT NULL DEFAULT 0,
    doc                JSONB NOT NULL,
    etl_updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_design_catalog_doc_gin
    ON analytics.design_catalog_doc USING GIN (doc jsonb_path_ops);

-- 2C. Party (Builder / Designer / Yard / Brokerage / Club / Marina) Repository
CREATE TABLE IF NOT EXISTS analytics.party_doc (
    doc_id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    canonical_key      TEXT NOT NULL UNIQUE,   -- 'PARTY:bill-tripp-jr'
    live_entity_id     UUID NOT NULL UNIQUE REFERENCES core.entity(entity_id),
    party_label        TEXT NOT NULL,
    roles              TEXT,
    doc                JSONB NOT NULL,
    etl_updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_party_doc_gin
    ON analytics.party_doc USING GIN (doc jsonb_path_ops);

-- 2D. Orphan & Unmatched Record Quarantine Log
CREATE TABLE IF NOT EXISTS analytics.etl_orphan_log (
    orphan_id          BIGSERIAL PRIMARY KEY,
    source_layer       TEXT NOT NULL,          -- 'BRONZE_USCG' | 'BRONZE_IMAGE'
    source_record_id   TEXT NOT NULL,
    raw_ref_key        TEXT,
    reason             TEXT NOT NULL,
    payload            JSONB NOT NULL,
    captured_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    resolved_at        TIMESTAMPTZ,
    UNIQUE (source_layer, source_record_id)
);
$FILE_TAG_1$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/02_analytics_jsonb_repository_ddl.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_2$
-- ============================================================================
-- SCRIPT 03: PL/PGSQL ETL PROCEDURES & MASTER ORCHESTRATOR
-- WHERE / WHEN: Run THIRD in pgAdmin 4 Query Tool (compiles ETL stored procedures)
-- WHAT IT DOES: Defines sp_build_party_docs(), sp_build_design_docs(),
--               sp_build_hull_docs() (natural-key resolution + orphan trap),
--               and the single master job wrapper sp_run_all_etl().
-- ============================================================================

-- 3A. Party Documents ETL
CREATE OR REPLACE PROCEDURE analytics.sp_build_party_docs()
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO analytics.party_doc (
        canonical_key, live_entity_id, party_label, roles, doc, etl_updated_at
    )
    SELECT
        'PARTY:' || TRIM(BOTH '-' FROM REGEXP_REPLACE(LOWER(e.label), '[^a-z0-9]+', '-', 'g')) AS canonical_key,
        e.entity_id,
        e.label,
        gp.roles,
        jsonb_strip_nulls(jsonb_build_object(
            'canonical_key', 'PARTY:' || TRIM(BOTH '-' FROM REGEXP_REPLACE(LOWER(e.label), '[^a-z0-9]+', '-', 'g')),
            'entity_id',     e.entity_id,
            'label',         e.label,
            'profile',       to_jsonb(gp) - 'entity_id',
            'aliases', COALESCE((
                SELECT jsonb_agg(jsonb_build_object('kind', a.kind, 'alias', a.alias, 'status', a.status))
                FROM ref.name_alias a
                WHERE e.label = ANY(a.canonical)
            ), '[]'::jsonb),
            'builder_mics', COALESCE((
                SELECT jsonb_agg(jsonb_build_object('mic', m.mic, 'status', m.status, 'seen', m.seen))
                FROM ref.builder_mic m
                WHERE m.builder = e.label
            ), '[]'::jsonb),
            'yard_profile',      (SELECT to_jsonb(gy) - 'entity_id' - 'name' FROM gold.yard gy WHERE gy.entity_id = e.entity_id),
            'brokerage_profile', (SELECT to_jsonb(gb) - 'entity_id' - 'name' FROM gold.brokerage gb WHERE gb.entity_id = e.entity_id),
            'marina_profile',    (SELECT to_jsonb(gm) - 'entity_id' - 'name' FROM gold.marina gm WHERE gm.entity_id = e.entity_id),
            'club_profile',      (SELECT to_jsonb(gc) - 'entity_id' - 'name' FROM gold.yacht_club gc WHERE gc.entity_id = e.entity_id)
        )),
        now()
    FROM core.entity e
    LEFT JOIN gold.party gp ON gp.entity_id = e.entity_id
    WHERE e.entity_type = 'party'
      AND e.merged_into IS NULL
    ON CONFLICT (canonical_key) DO UPDATE
    SET
        live_entity_id = EXCLUDED.live_entity_id,
        party_label    = EXCLUDED.party_label,
        roles          = EXCLUDED.roles,
        doc            = EXCLUDED.doc,
        etl_updated_at = now()
    WHERE analytics.party_doc.doc IS DISTINCT FROM EXCLUDED.doc;
END;
$$;

-- 3B. Design Catalog Documents ETL
CREATE OR REPLACE PROCEDURE analytics.sp_build_design_docs()
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO analytics.design_catalog_doc (
        canonical_key, live_entity_id, design_label, hulls_on_file, doc, etl_updated_at
    )
    SELECT
        'DESIGN:' || TRIM(BOTH '-' FROM REGEXP_REPLACE(LOWER(e.label), '[^a-z0-9]+', '-', 'g')) AS canonical_key,
        e.entity_id,
        e.label,
        COALESCE(dp.hulls_on_file, 0)::int,
        jsonb_strip_nulls(jsonb_build_object(
            'canonical_key', 'DESIGN:' || TRIM(BOTH '-' FROM REGEXP_REPLACE(LOWER(e.label), '[^a-z0-9]+', '-', 'g')),
            'entity_id',     e.entity_id,
            'label',         e.label,
            'profile',       (SELECT to_jsonb(gd) - 'entity_id' FROM gold.design gd WHERE gd.entity_id = e.entity_id),
            'production',    (SELECT to_jsonb(dp2) - 'design_id' - 'design' FROM gold.design_production dp2 WHERE dp2.design_id = e.entity_id),
            'price_trends',  COALESCE((
                SELECT jsonb_agg(jsonb_strip_nulls(to_jsonb(pt) - 'design_id' - 'design') ORDER BY pt.decade)
                FROM gold.design_price_trend pt
                WHERE pt.design_id = e.entity_id
            ), '[]'::jsonb),
            'catalog_clusters', COALESCE((
                SELECT jsonb_agg(jsonb_strip_nulls(to_jsonb(dc) - 'design_id'))
                FROM ref.design_cluster dc
                WHERE dc.design_id = e.entity_id
            ), '[]'::jsonb),
            'lineage', COALESCE((
                SELECT jsonb_agg(jsonb_build_object(
                    'rel_type',      r.rel_type,
                    'role',          r.role,
                    'related_label', COALESCE(fe.label, te.label),
                    'related_id',    COALESCE(fe.entity_id, te.entity_id)
                ))
                FROM gold.relationship_current r
                LEFT JOIN core.entity fe ON fe.entity_id = r.from_entity AND r.to_entity = e.entity_id
                LEFT JOIN core.entity te ON te.entity_id = r.to_entity   AND r.from_entity = e.entity_id
                WHERE (r.from_entity = e.entity_id OR r.to_entity = e.entity_id)
                  AND r.rel_type <> 'instance_of_design'
            ), '[]'::jsonb),
            'approved_images', COALESCE((
                SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                    'image_id',   i.image_id,
                    'kind',       i.kind,
                    'depicts',    i.depicts,
                    'title',      i.title,
                    'local_path', i.local_path,
                    'license',    i.license,
                    'credit',     i.credit
                )))
                FROM bronze.image i
                WHERE i.design_id = e.entity_id
                  AND i.status = 'accepted'
            ), '[]'::jsonb)
        )),
        now()
    FROM core.entity e
    LEFT JOIN gold.design_production dp ON dp.design_id = e.entity_id
    WHERE e.entity_type = 'design'
      AND e.merged_into IS NULL
    ON CONFLICT (canonical_key) DO UPDATE
    SET
        live_entity_id = EXCLUDED.live_entity_id,
        design_label   = EXCLUDED.design_label,
        hulls_on_file  = EXCLUDED.hulls_on_file,
        doc            = EXCLUDED.doc,
        etl_updated_at = now()
    WHERE analytics.design_catalog_doc.doc IS DISTINCT FROM EXCLUDED.doc;
END;
$$;

-- 3C. Hull Dossier Documents ETL + Orphan Quarantine & Auto-Reconciliation
CREATE OR REPLACE PROCEDURE analytics.sp_build_hull_docs()
LANGUAGE plpgsql
AS $$
BEGIN
    WITH live_hulls AS (
        SELECT
            e.entity_id,
            e.label,
            NULLIF(UPPER(REGEXP_REPLACE(MAX(c.value_text) FILTER (WHERE c.attribute = 'hin'), '[^A-Z0-9]', '', 'g')), '') AS hin,
            NULLIF(UPPER(REGEXP_REPLACE(MAX(c.value_text) FILTER (WHERE c.attribute = 'official_number'), '[^A-Z0-9]', '', 'g')), '') AS official_num,
            MAX(c.value ->> 'number') FILTER (WHERE c.attribute = 'registration') AS reg_num
        FROM core.entity e
        LEFT JOIN core.claim c
          ON c.entity_id = e.entity_id
         AND c.recorded_to IS NULL
         AND c.status <> 'rejected'
         AND c.attribute IN ('hin', 'official_number', 'registration')
        WHERE e.entity_type = 'hull'
          AND e.merged_into IS NULL
        GROUP BY e.entity_id, e.label
    ),
    keyed_hulls AS (
        SELECT
            lh.*,
            CASE
                WHEN lh.hin IS NOT NULL AND LENGTH(lh.hin) >= 10 THEN 'HIN:' || lh.hin
                WHEN lh.official_num IS NOT NULL                THEN 'USCG:' || lh.official_num
                WHEN lh.reg_num IS NOT NULL                     THEN 'REG:' || lh.reg_num
                ELSE 'UUID:' || lh.entity_id::text
            END AS canonical_hull_key,
            CASE
                WHEN lh.hin IS NOT NULL AND LENGTH(lh.hin) >= 10 THEN 'HIN'
                WHEN lh.official_num IS NOT NULL                THEN 'OFFICIAL_NUM'
                WHEN lh.reg_num IS NOT NULL                     THEN 'REGISTRY'
                ELSE 'SYNTHETIC_UUID'
            END AS identity_tier
        FROM live_hulls lh
    )
    INSERT INTO analytics.hull_dossier_doc (
        canonical_hull_key, live_entity_id, identity_tier, completeness_pct, has_uscg, has_broker, doc, etl_updated_at
    )
    SELECT
        kh.canonical_hull_key,
        kh.entity_id,
        kh.identity_tier,
        gold.dossier_completeness(kh.entity_id),
        EXISTS (
            SELECT 1 FROM core.claim c
             WHERE c.entity_id = kh.entity_id AND c.attribute = 'uscg_status' AND c.recorded_to IS NULL
        ),
        EXISTS (
            SELECT 1 FROM core.relationship r
             WHERE r.to_entity = kh.entity_id AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
        ),
        jsonb_strip_nulls(jsonb_build_object(
            'canonical_key', kh.canonical_hull_key,
            'entity_id',     kh.entity_id,
            'label',         kh.label,
            'identity_tier', kh.identity_tier,
            'profile',       (SELECT to_jsonb(gh) - 'entity_id' FROM gold.hull gh WHERE gh.entity_id = kh.entity_id),
            'survival',      (SELECT to_jsonb(gs) - 'hull_id' - 'label' FROM gold.hull_survival gs WHERE gs.hull_id = kh.entity_id),
            'care',          (SELECT to_jsonb(gc) - 'entity_id' - 'name' FROM gold.hull_care gc WHERE gc.entity_id = kh.entity_id),
            'accepted_facts', COALESCE((
                SELECT jsonb_object_agg(c.attribute, c.value)
                FROM gold.claim_current c
                WHERE c.entity_id = kh.entity_id AND NOT c.multi_valued
            ), '{}'::jsonb),
            'multi_facts', COALESCE((
                SELECT jsonb_object_agg(attr, vals)
                FROM (
                    SELECT c.attribute AS attr, jsonb_agg(c.value) AS vals
                    FROM gold.claim_current c
                    WHERE c.entity_id = kh.entity_id AND c.multi_valued
                    GROUP BY c.attribute
                ) mv
            ), '{}'::jsonb),
            'disputed_or_proposed', COALESCE((
                SELECT jsonb_agg(jsonb_build_object(
                    'claim_id',   c.claim_id,
                    'attribute',  c.attribute,
                    'value',      c.value,
                    'status',     c.status,
                    'confidence', c.confidence,
                    'source_tag', s.tag
                ))
                FROM core.claim c
                LEFT JOIN bronze.source s ON s.source_id = c.source_id
                WHERE c.entity_id = kh.entity_id
                  AND c.recorded_to IS NULL
                  AND c.status IN ('proposed', 'disputed')
            ), '[]'::jsonb),
            'uscg_snapshots', COALESCE((
                SELECT jsonb_agg(jsonb_strip_nulls(to_jsonb(u)))
                FROM bronze.uscg_vessel u
                WHERE (kh.official_num IS NOT NULL AND u.official_number = kh.official_num)
                   OR (kh.hin IS NOT NULL AND UPPER(REGEXP_REPLACE(u.hin, '[^A-Z0-9]', '', 'g')) = kh.hin)
            ), '[]'::jsonb),
            'broker_listings', COALESCE((
                SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                    'listing_id', l.entity_id,
                    'label',      l.label,
                    'status',     l.listing_status,
                    'ask_price',  l.ask_price,
                    'location',   l.location,
                    'brokers',    l.brokers
                )))
                FROM core.relationship r
                JOIN gold.listing l ON l.entity_id = r.from_entity
                WHERE r.to_entity = kh.entity_id
                  AND r.rel_type = 'listing_of'
                  AND r.recorded_to IS NULL
                  AND r.status <> 'rejected'
            ), '[]'::jsonb)
        )),
        now()
    FROM keyed_hulls kh
    ON CONFLICT (canonical_hull_key) DO UPDATE
    SET
        live_entity_id   = EXCLUDED.live_entity_id,
        identity_tier    = EXCLUDED.identity_tier,
        completeness_pct = EXCLUDED.completeness_pct,
        has_uscg         = EXCLUDED.has_uscg,
        has_broker       = EXCLUDED.has_broker,
        doc              = EXCLUDED.doc,
        etl_updated_at   = now()
    WHERE analytics.hull_dossier_doc.doc IS DISTINCT FROM EXCLUDED.doc;

    -- Quarantine unmatched USCG vessels
    INSERT INTO analytics.etl_orphan_log (source_layer, source_record_id, raw_ref_key, reason, payload)
    SELECT
        'BRONZE_USCG',
        u.snapshot || ':' || u.vessel_id,
        COALESCE(u.hin, u.official_number),
        'UNMATCHED_USCG_VESSEL',
        jsonb_strip_nulls(to_jsonb(u))
    FROM bronze.uscg_vessel u
    WHERE NOT EXISTS (
        SELECT 1 FROM analytics.hull_dossier_doc d
        WHERE d.canonical_hull_key IN (
            'HIN:'  || UPPER(REGEXP_REPLACE(COALESCE(u.hin, ''), '[^A-Z0-9]', '', 'g')),
            'USCG:' || UPPER(REGEXP_REPLACE(COALESCE(u.official_number, ''), '[^A-Z0-9]', '', 'g'))
        )
    )
    ON CONFLICT (source_layer, source_record_id) DO NOTHING;

    -- Auto-resolve previously quarantined USCG rows if a matching hull has arrived
    UPDATE analytics.etl_orphan_log o
       SET resolved_at = now()
     WHERE o.source_layer = 'BRONZE_USCG'
       AND o.resolved_at IS NULL
       AND EXISTS (
           SELECT 1 FROM analytics.hull_dossier_doc d
           WHERE d.canonical_hull_key IN ('HIN:' || COALESCE(o.raw_ref_key, ''), 'USCG:' || COALESCE(o.raw_ref_key, ''))
       );

    -- Quarantine unlinked images
    INSERT INTO analytics.etl_orphan_log (source_layer, source_record_id, raw_ref_key, reason, payload)
    SELECT
        'BRONZE_IMAGE',
        i.image_id::text,
        i.subject,
        'UNLINKED_IMAGE_ENTITY',
        jsonb_strip_nulls(to_jsonb(i))
    FROM bronze.image i
    WHERE i.design_id IS NULL AND i.party_id IS NULL
    ON CONFLICT (source_layer, source_record_id) DO NOTHING;
END;
$$;

-- 3D. Master ETL Wrapper (Single Entry Point)
CREATE OR REPLACE PROCEDURE analytics.sp_run_all_etl()
LANGUAGE plpgsql
AS $$
BEGIN
    CALL analytics.sp_build_party_docs();
    CALL analytics.sp_build_design_docs();
    CALL analytics.sp_build_hull_docs();
END;
$$;
$FILE_TAG_2$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/03_etl_procedures_and_orchestrator.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_3$
-- ============================================================================
-- SCRIPT 04: REPORTING VIEWS & PGADMIN 4 LIVE EVALUATION DEMO SUITE
-- WHERE / WHEN: Run FOURTH in pgAdmin 4 Query Tool (for live demo & Visual Explain)
-- WHAT IT DOES: Creates flattened analytical views over JSONB, executes the
--               ETL, audits collisions/orphans, demos the JSONB tree viewer,
--               benchmarks GIN vs. SeqScan in Visual Explain (F7), and checks
--               TOAST storage & active locks.
-- ============================================================================

-- 4A. Create Flattened Analytical & Data-Quality Audit Views
CREATE OR REPLACE VIEW analytics.vw_hull_report AS
SELECT
    d.canonical_hull_key,
    d.identity_tier,
    d.completeness_pct,
    d.has_uscg,
    d.has_broker,
    d.doc ->> 'label'                                        AS hull_label,
    d.doc #>> '{profile,name}'                               AS vessel_name,
    d.doc #>> '{profile,design_name}'                        AS design_name,
    d.doc #>> '{profile,builders}'                           AS builder,
    (d.doc #>> '{profile,year_built}')::int                  AS year_built,
    (d.doc #>> '{profile,loa_ft}')::numeric                  AS loa_ft,
    (d.doc #>> '{profile,comfort_ratio}')::numeric           AS comfort_ratio,
    d.doc #>> '{survival,survival}'                          AS survival_status,
    (d.doc #>> '{care,care_score}')::numeric                 AS care_score,
    jsonb_array_length(COALESCE(d.doc -> 'uscg_snapshots', '[]'::jsonb))       AS uscg_snapshot_count,
    jsonb_array_length(COALESCE(d.doc -> 'broker_listings', '[]'::jsonb))      AS broker_listing_count,
    jsonb_array_length(COALESCE(d.doc -> 'disputed_or_proposed', '[]'::jsonb)) AS open_conflicts
FROM analytics.hull_dossier_doc d;

CREATE OR REPLACE VIEW analytics.vw_etl_quality_summary AS
SELECT
    identity_tier,
    has_uscg,
    has_broker,
    count(*) AS total_hulls,
    round(avg(completeness_pct), 1) AS avg_completeness_pct,
    count(*) FILTER (WHERE jsonb_array_length(COALESCE(doc -> 'disputed_or_proposed', '[]'::jsonb)) > 0) AS hulls_with_conflicts
FROM analytics.hull_dossier_doc
GROUP BY identity_tier, has_uscg, has_broker
ORDER BY total_hulls DESC;

-- 4B. Run Master ETL & Audit Identity Tiers / Collisions / Orphans
CALL analytics.sp_run_all_etl();

SELECT * FROM analytics.vw_etl_quality_summary;

SELECT
    canonical_hull_key,
    hull_label,
    identity_tier,
    completeness_pct,
    uscg_snapshot_count,
    broker_listing_count,
    open_conflicts
FROM analytics.vw_hull_report
WHERE (has_uscg AND has_broker) OR open_conflicts > 0
ORDER BY open_conflicts DESC, uscg_snapshot_count DESC
LIMIT 15;

SELECT
    source_layer,
    reason,
    count(*) AS total_quarantined,
    count(*) FILTER (WHERE resolved_at IS NOT NULL) AS auto_reconciled
FROM analytics.etl_orphan_log
GROUP BY source_layer, reason;

-- 4C. Built-in JSONB Tree Viewer Demo (double-click 'doc' cell in Data Output)
SELECT canonical_hull_key, identity_tier, completeness_pct, doc
FROM analytics.hull_dossier_doc
ORDER BY completeness_pct DESC
LIMIT 10;

-- 4D. Visual Explain (F7): GIN Index (@>) vs. Sequential Scan (->>)
ANALYZE analytics.hull_dossier_doc;

-- Highlight and press F7: Uses idx_hull_dossier_doc_gin
SET enable_seqscan = off;
SELECT canonical_hull_key, doc ->> 'label' AS hull_label, completeness_pct
FROM analytics.hull_dossier_doc
WHERE doc @> '{"profile": {"build_country": "US"}}';
RESET enable_seqscan;

-- Highlight and press F7: Forces Sequential Scan
SELECT canonical_hull_key, doc ->> 'label' AS hull_label, completeness_pct
FROM analytics.hull_dossier_doc
WHERE doc #>> '{profile,build_country}' = 'US';

-- 4E. Storage Footprint (Heap vs. TOAST vs. GIN Index) & Active Locks Check
SELECT
    schemaname || '.' || relname AS relation_name,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid))       AS heap_size,
    pg_size_pretty(pg_indexes_size(relid))        AS index_size,
    n_live_tup                                    AS live_rows,
    n_dead_tup                                    AS dead_rows,
    last_autovacuum
FROM pg_stat_user_tables
WHERE schemaname IN ('analytics', 'core', 'bronze')
ORDER BY pg_total_relation_size(relid) DESC;

SELECT
    pid,
    usename,
    application_name,
    state,
    wait_event_type,
    wait_event,
    now() - query_start AS duration,
    left(query, 90)     AS active_query
FROM pg_stat_activity
WHERE datname = current_database()
  AND pid <> pg_backend_pid()
ORDER BY query_start ASC;
$FILE_TAG_3$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/04_reporting_views_and_live_demo.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_4$
-- ============================================================================
-- SCRIPT 05: OPTIONAL RESET / CLEANUP SCRIPT
-- WHERE / WHEN: Run ONLY if you want to wipe the 'analytics' JSONB repository
--               and re-run Scripts 02 -> 04 cleanly between demo rehearsals.
-- WHAT IT DOES: Drops the 'analytics' schema and all generated JSONB tables,
--               views, and ETL procedures without touching your source tables.
-- ============================================================================

DROP SCHEMA IF EXISTS analytics CASCADE;
$FILE_TAG_4$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/05_reset_analytics_schema.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_5$
Here is a complete, copy-pasteable shell script (run_sql_batch.sh) that finds all *.sql files under /Users/bj/nala-project, executes them sequentially using the psql binary bundled inside pgAdmin 4, and writes only exceptions to a log file.
Because you are already authenticated or managing your connection context (such as via a .pgpass file, Azure AD token, or active session variables), the script relies on standard PostgreSQL environment variables or defaults without hardcoding passwords.

1. Save the Script

Save this as /Users/bj/nala-project/run_sql_batch.sh:
bash
#!/usr/bin/env bash
set -u

# --- Configuration ---
SEARCH_DIR="/Users/bj/nala-project"
LOG_FILE="/Users/bj/nala-project/exceptions.log"

# Add pgAdmin 4's bundled psql to PATH (fallback if psql isn't already installed globally)
export PATH="/Applications/pgAdmin 4.app/Contents/SharedSupport:$PATH"

# Azure PostgreSQL connection settings (uncomment/set if not already exported in your shell)
# export PGHOST="://azure.com"
# export PGPORT="5432"
# export PGDATABASE="your_database"
# export PGUSER="your_owner_user"
export PGSSLMODE="${PGSSLMODE:-require}"

# --- Execution ---
if ! command -v psql >/dev/null 2>&1; then
  echo "Error: psql not found. Ensure pgAdmin 4 is in /Applications or install libpq."
  exit 1
fi

> "$LOG_FILE"
echo "Starting batch run at $(date)..."

total=0
failed=0

while IFS= read -r -d '' file; do
  ((total++))

  # Run silently (-q), ignore ~/.psqlrc (-X), continue on error (ON_ERROR_STOP=0),
  # discard standard output (>/dev/null), and capture only stderr (2>&1)
  ERR=$(psql -v ON_ERROR_STOP=0 -q -X -f "$file" 2>&1 >/dev/null)

  if [ -n "$ERR" ]; then
    ((failed++))
    {
      echo "=========================================="
      echo "FILE: $file"
      echo "TIME: $(date '+%Y-%m-%d %H:%M:%S')"
      echo "------------------------------------------"
      echo "$ERR"
      echo ""
    } >> "$LOG_FILE"
  fi
done < <(find "$SEARCH_DIR" -type f -name "*.sql" -print0 | sort -z)

echo "Completed: $total scripts run | $failed scripts with exceptions."
echo "Exceptions saved to: $LOG_FILE"
Use code with caution.

2. Make It Executable and Run

Open your macOS Terminal and run:
bash
chmod +x /Users/bj/nala-project/run_sql_batch.sh
/Users/bj/nala-project/run_sql_batch.sh
Use code with caution.

Key Details

• Safe Filename Handling (-print0 / sort -z): Safely processes .sql paths even if folder or file names contain spaces, while sorting them alphabetically.
• Owner & Connection Context: Uses PGSSLMODE=require (standard for Azure PostgreSQL) and inherits your active PGHOST, PGDATABASE, PGUSER, or ~/.pgpass credentials.
• Clean Exception Output: Discards stdout (CREATE TABLE, ALTER TABLE, GRANT, etc.) and captures stderr (ERROR:, FATAL:, and NOTICE: warnings if emitted) grouped by file path in exceptions.log.
Would you like to filter out PostgreSQL NOTICE messages (like "relation already exists, skipping") so exceptions.log strictly captures hard ERRORs, or do you need to pass specific Azure connection parameters inline?

$FILE_TAG_5$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/data/scehma_build_wrapper_script.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_6$
-- The Nala Project: catalog schema v0 (DRAFT for review with Bernard, Nov 25, 2026)
-- Target: Azure Database for PostgreSQL Flexible Server (decision 21).
-- Derived from research/COMPARISON_ANNA_NALA_LAMLASH.md: "D#" comments point to its distinctions table.
-- Not yet run against a database. Member, media and cost tables come in v1 (see DATA_DICTIONARY.md).

CREATE EXTENSION IF NOT EXISTS vector;     -- pgvector, for document search later
CREATE EXTENSION IF NOT EXISTS citext;

-- ---------- Enums ----------
CREATE TYPE build_type     AS ENUM ('one_off', 'semi_custom_series', 'production', 'production_customized');   -- D1
CREATE TYPE party_role     AS ENUM ('brand', 'hull_builder', 'finisher', 'designer', 'interior_designer',
                                    'project_manager', 'spar_maker', 'refit_yard', 'broker');                 -- D3
CREATE TYPE keel_type      AS ENUM ('fin', 'full', 'keel_centerboard', 'pure_centerboard', 'bulb', 'lifting'); -- D5
CREATE TYPE rig_type       AS ENUM ('sloop', 'cutter', 'yawl', 'ketch', 'schooner', 'cat');
CREATE TYPE spec_basis     AS ENUM ('designed', 'as_built', 'measured', 'after_refit', 'broker_claimed', 'class_proxy'); -- D9
CREATE TYPE owner_type     AS ENUM ('private', 'institution', 'charity', 'company', 'syndicate', 'unknown');  -- D11
CREATE TYPE listing_status AS ENUM ('active', 'withdrawn', 'sold', 'not_for_sale', 'unknown');
CREATE TYPE confidence     AS ENUM ('confirmed', 'multi_source', 'single_source', 'proxy', 'disputed');

-- ---------- Sources (every fact points here) ----------
CREATE TABLE source (
    source_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tag           text,                          -- e.g. 'WB', 'YW', 'PERRY'
    url           text,
    title         text,
    publisher     text,
    published_on  date,
    retrieved_at  timestamptz NOT NULL DEFAULT now(),
    content_hash  text,
    kind          text CHECK (kind IN ('builder','designer','press','broker','class_data','registry','owner','other'))
);

-- ---------- Parties: builders, designers, yards, brokers (firms or people) ----------
CREATE TABLE party (
    party_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       text NOT NULL,
    kind       text NOT NULL CHECK (kind IN ('firm','person')),
    country    char(2),                          -- ISO 3166; 'TW' allowed, 'CN' builds excluded at hull level
    city       text,
    active_from int,
    active_to   int,
    notes      text
);

-- ---------- Designs and classes ----------
CREATE TABLE design (
    design_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          text NOT NULL,                 -- 'Seguin 52', 'Little Harbor 58', 'ANNA (one-off)'
    designer_id   bigint REFERENCES party,
    design_no     text,                          -- e.g. S&S design number
    year          int,
    parent_design_id bigint REFERENCES design,   -- LH 59 derived from LH 58/60 (D2)
    brand         citext                         -- checked against banned_brand
);

-- ---------- Admission standard (decision 23, ADMISSION_STANDARD.md) ----------
CREATE TABLE banned_brand (
    brand      citext PRIMARY KEY,             -- 'Hunter'
    added_on   date NOT NULL DEFAULT current_date,
    added_by   text NOT NULL DEFAULT 'Bernard'
);

INSERT INTO banned_brand (brand) VALUES
    ('Hunter'), ('Catalina'), ('Beneteau'), ('Jeanneau'), ('Bavaria');

CREATE TABLE model_admission (
    admission_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    design_id    bigint NOT NULL REFERENCES design,
    tier         smallint CHECK (tier BETWEEN 1 AND 3),
    decision     text NOT NULL CHECK (decision IN ('admitted','rejected','pending','banned')),
    points_met   text[],                       -- {P1,P2,P3,...}
    pedigree_exception boolean NOT NULL DEFAULT false,  -- admitted below the $200K all-in floor
    reasons      text,
    approved_by  text,                         -- 'Bernard'
    decided_on   date NOT NULL DEFAULT current_date,
    superseded_by bigint REFERENCES model_admission    -- re-scoring keeps history
);
CREATE INDEX ON model_admission (design_id, decided_on DESC);

CREATE TABLE admission_evidence (              -- every point needs a source
    admission_id bigint REFERENCES model_admission ON DELETE CASCADE,
    point        text NOT NULL CHECK (point IN ('P1','P2','P3','P4','P5','P6','HARD')),
    note         text,
    source_id    bigint REFERENCES source,
    PRIMARY KEY (admission_id, point, source_id)
);

-- ---------- Hulls (one row per physical boat) ----------
CREATE TABLE hull (
    hull_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    design_id      bigint REFERENCES design,
    build_type     build_type NOT NULL,                                   -- D1
    year_built     int,
    launched_on    date,
    build_country  char(2) NOT NULL,
    hull_no        text,
    rig            rig_type,
    keel           keel_type,                                             -- D5
    flag_state     char(2),                                               -- D10
    duty_status    text CHECK (duty_status IN ('us_duty_paid','foreign_duty_unpaid','unknown')),
    -- No PRC builds (decision 7). Hong Kong builds allowed only before the 1 Jul 1997 handover (decision 29);
    -- 1997 HK hulls are excluded here and go to curator review with their exact build date.
    in_scope       boolean GENERATED ALWAYS AS (
                     build_country <> 'CN'
                     AND NOT (build_country = 'HK' AND COALESCE(year_built, 9999) >= 1997)
                   ) STORED,
    notes          text
);

CREATE TABLE hull_name (                       -- names change over time
    hull_id   bigint REFERENCES hull ON DELETE CASCADE,
    name      citext NOT NULL,
    from_date date,
    to_date   date,
    PRIMARY KEY (hull_id, name)
);

CREATE TABLE hull_identifier (
    hull_id bigint REFERENCES hull ON DELETE CASCADE,
    kind    text CHECK (kind IN ('HIN','USCG_DOC','MMSI','IMO','SAIL_NO','YATCO_ID')),
    value   text NOT NULL,
    PRIMARY KEY (kind, value)
);

CREATE TABLE hull_party (                      -- D3: who did what on this hull
    hull_id   bigint REFERENCES hull ON DELETE CASCADE,
    party_id  bigint REFERENCES party,
    role      party_role NOT NULL,
    source_id bigint REFERENCES source,
    PRIMARY KEY (hull_id, party_id, role)
);

CREATE TABLE hull_deviation (                  -- D2: hull differs from its base design
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'loa', 'air_draft', 'aft_deck'
    base_value  text,
    hull_value  text,
    reason      text,                          -- 'clear 75 ft bridges'
    source_id   bigint REFERENCES source
);

-- ---------- Specs: one row per basis per date (D9) ----------
CREATE TABLE spec (
    spec_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id        bigint REFERENCES hull ON DELETE CASCADE,
    design_id      bigint REFERENCES design,   -- class-level specs (proxies) hang here
    basis          spec_basis NOT NULL,
    effective_from date,
    loa_ft numeric(6,2), lwl_ft numeric(6,2), beam_ft numeric(5,2),
    draft_min_ft numeric(5,2), draft_max_ft numeric(5,2),            -- D5: board up / down
    air_draft_ft numeric(6,2),
    displacement_lb numeric(9), ballast_lb numeric(9),
    sail_area_sqft numeric(7,1), i_ft numeric(6,2), j_ft numeric(6,2), p_ft numeric(6,2), e_ft numeric(6,2),
    fuel_gal numeric(6), water_gal numeric(6), holding_gal numeric(6),
    staterooms smallint, heads smallint, berths smallint,
    source_id      bigint REFERENCES source,
    CHECK (hull_id IS NOT NULL OR design_id IS NOT NULL),
    -- Derived ratios (SPECS_AND_RATINGS.md)
    hull_speed_kn  numeric GENERATED ALWAYS AS (1.34 * sqrt(lwl_ft)) STORED,
    d_l            numeric GENERATED ALWAYS AS ((displacement_lb / 2240.0) / power(lwl_ft / 100.0, 3)) STORED,
    sa_d           numeric GENERATED ALWAYS AS (sail_area_sqft / power(displacement_lb / 64.0, 2.0/3)) STORED,
    csf            numeric GENERATED ALWAYS AS (beam_ft / power(displacement_lb / 64.0, 1.0/3)) STORED,
    comfort_ratio  numeric GENERATED ALWAYS AS (displacement_lb / (0.65 * (0.7*lwl_ft + 0.3*loa_ft) * power(beam_ft, 4.0/3))) STORED,
    ballast_ratio  numeric GENERATED ALWAYS AS (ballast_lb / NULLIF(displacement_lb, 0)) STORED
);

-- ---------- Construction (D4) ----------
CREATE TABLE construction (
    hull_id       bigint PRIMARY KEY REFERENCES hull ON DELETE CASCADE,
    hull_material text,                        -- 'wood_composite', 'frp', 'aluminum', 'steel'
    methods       text[],                      -- {cold_molded, vacuum_infused, cnc_mold, cnc_modules}
    resin         text,                        -- 'epoxy', 'vinylester', 'polyester'
    deck          text,
    source_id     bigint REFERENCES source
);

CREATE TABLE laminate_layer (
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    layer_no    smallint NOT NULL,             -- 1 = innermost
    material    text NOT NULL,                 -- 'Douglas fir V-groove strip', 'western red cedar veneer'
    thickness_in numeric(5,3),
    orientation text,                          -- 'longitudinal', 'diagonal', 'biaxial'
    source_id   bigint REFERENCES source,
    PRIMARY KEY (hull_id, layer_no)
);

-- ---------- Rig (D6) and equipment (D7) ----------
CREATE TABLE rig_detail (
    hull_id          bigint REFERENCES hull ON DELETE CASCADE,
    effective_from   date,
    spar_maker_id    bigint REFERENCES party,
    mast_material    text,                     -- 'carbon', 'aluminum', 'unknown'
    standing_rigging text,                     -- 'carbon uni', 'rod', 'wire'
    spreaders        smallint,
    main_furling     text,                     -- 'in_boom', 'in_mast', 'none'
    headsail         text,                     -- 'self_tacking', 'non_overlapping', 'genoa_135'
    source_id        bigint REFERENCES source
);

CREATE TABLE equipment (
    hull_id      bigint REFERENCES hull ON DELETE CASCADE,
    category     text NOT NULL,                -- 'engine', 'generator', 'anchor_system', 'boarding', 'battery', 'hvac', 'nav'
    make         text,
    model        text,
    rating       text,                         -- '160 hp', '7 kW'
    installed_on date,
    removed_on   date,
    source_id    bigint REFERENCES source
);

-- ---------- Claims: conflicting facts are kept, not overwritten (D8) ----------
CREATE TABLE claim (
    claim_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'launched_on', 'engine_hp', 'loa_ft'
    value       text NOT NULL,
    source_id   bigint NOT NULL REFERENCES source,
    confidence  confidence NOT NULL,
    is_accepted boolean NOT NULL DEFAULT false,
    note        text
);
CREATE UNIQUE INDEX one_accepted_claim ON claim (hull_id, field) WHERE is_accepted;

-- ---------- Point-in-time observations (D14) ----------
CREATE TABLE observation (
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'engine_hours', 'location', 'condition'
    value       text NOT NULL,
    observed_on date,
    source_id   bigint REFERENCES source
);

-- ---------- Ownership without identities (D11) ----------
CREATE TABLE ownership_period (
    hull_id    bigint REFERENCES hull ON DELETE CASCADE,
    owner_type owner_type NOT NULL,
    from_date  date,
    to_date    date,
    home_port  text,
    source_id  bigint REFERENCES source
);

-- ---------- Market (D10) ----------
CREATE TABLE listing (
    listing_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    broker_id   bigint REFERENCES party,
    listed_on   date,
    removed_on  date,
    location    text,
    ask_price   numeric(12,2),
    currency    char(3) DEFAULT 'USD',
    status      listing_status NOT NULL DEFAULT 'unknown',
    sale_terms  text,                          -- 'lease_to_own', 'auction', 'standard'
    restriction text,                          -- 'not for sale/charter to US residents in US waters'
    source_id   bigint REFERENCES source
);

-- ---------- Brokers, listing syndication, site policy (decision 33, research/BROKERS.md) ----------
CREATE TABLE broker_licence (
    party_id   bigint REFERENCES party ON DELETE CASCADE,   -- the broker (person)
    authority  text NOT NULL,                              -- e.g. 'FL DBPR yacht & ship broker'
    licence_no text,
    valid_to   date,
    source_id  bigint REFERENCES source,
    PRIMARY KEY (party_id, authority)
);

CREATE TABLE listing_appearance (                -- one listing contract shows up on many sites
    listing_id    bigint REFERENCES listing ON DELETE CASCADE,
    platform      text NOT NULL,                   -- 'broker_site', 'YATCO', 'IYBA MLS', 'YouTube', …
    platform_id   text,                            -- e.g. YATCO 272424, YouTube video id
    url           text,
    first_seen    timestamptz NOT NULL DEFAULT now(),
    last_seen     timestamptz,
    ask_price     numeric(12,2),                   -- price as shown on that appearance
    source_id     bigint REFERENCES source,
    PRIMARY KEY (listing_id, platform, platform_id)
);

CREATE TABLE site_policy (                       -- may the collector touch this site? (tools/site_policy_check.py)
    site        text PRIMARY KEY,                  -- base URL
    party_id    bigint REFERENCES party,
    checked_on  date NOT NULL,
    robots      text,                              -- allowed / disallowed / none / unreachable
    bot_protection boolean,
    tos_url     text,
    tos_flags   text,
    verdict     text NOT NULL CHECK (verdict IN ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','GREEN_LICENSED')),
    reviewed_by text,                              -- Bernard, after reading the ToS
    notes       text
);

CREATE TABLE media_channel (                     -- e.g. a broker's YouTube channel; link/embed only (decision 16)
    party_id    bigint REFERENCES party ON DELETE CASCADE,
    platform    text NOT NULL,                     -- 'YouTube', 'Vimeo', …
    channel_url text NOT NULL,
    PRIMARY KEY (party_id, platform)
);

-- ---------- Events: races, launches, refits, incidents (D13) ----------
CREATE TABLE event (
    event_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id    bigint REFERENCES hull ON DELETE CASCADE,
    kind       text NOT NULL CHECK (kind IN ('launch','race','refit','survey','incident','passage','award','donation')),
    event_date date,
    title      text,
    result     text,                           -- 'first place, Spirit of Tradition'
    yard_id    bigint REFERENCES party,
    details    jsonb,
    source_id  bigint REFERENCES source
);

-- ---------- Data quality per hull (D15) ----------
CREATE VIEW hull_quality AS
SELECT h.hull_id,
       count(DISTINCT c.source_id)                                AS sources,
       count(*) FILTER (WHERE c.confidence = 'disputed')          AS disputed_claims,
       count(*) FILTER (WHERE c.confidence = 'proxy')             AS proxy_claims
FROM hull h LEFT JOIN claim c USING (hull_id)
GROUP BY h.hull_id;
$FILE_TAG_6$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/data/schema_v0.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_7$
-- Curation replay EXPORT (decision 71): every curator / rule decision on dev, keyed by things that are the same in any
-- rebuilt database: entity (type, label), attribute + value, source (url, content hash). Never database ids.
-- Run: db/curation/replay.sh export   (writes data/curation/replay.json)
WITH ent AS (SELECT entity_id, entity_type AS t, label AS l FROM core.entity WHERE merged_into IS NULL)
SELECT jsonb_build_object(
  'made_at', now(),
  'ref', jsonb_build_object(
     'name_alias',          (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.name_alias x),
     'power_exclusion',     (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.power_exclusion x),
     'admission_exception', (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.admission_exception x),
     'builder_mic',         (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.builder_mic x),
     'distinct_designs',    (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.distinct_designs x)),
  'catalog', (SELECT coalesce(jsonb_agg(jsonb_build_object('builder', c.builder, 'length_ft', c.length_ft, 'year_min', c.year_min,
                 'year_max', c.year_max, 'boats', c.boats, 'median_len', c.median_len, 'median_beam', c.median_beam,
                 'year_from', c.year_from, 'year_to', c.year_to, 'examples', c.examples, 'source', c.source,
                 'status', c.status, 'model_name', c.model_name, 'design', d.l, 'decided_by', c.decided_by)), '[]')
                FROM ref.design_cluster c LEFT JOIN ent d ON d.entity_id = c.design_id),
  'claims', (SELECT coalesce(jsonb_agg(jsonb_build_object('t', e.t, 'l', e.l, 'attr', c.attribute, 'value', c.value,
                 'url', s.url, 'hash', s.content_hash, 'status', c.status, 'by', c.decided_by, 'reason', c.decision_reason,
                 'kind', c.asserted_kind, 'basis', c.basis, 'confidence', c.confidence, 'note', c.note,
                 'from', lower(c.valid_period))), '[]')
               FROM core.claim c JOIN ent e ON e.entity_id = c.entity_id LEFT JOIN bronze.source s ON s.source_id = c.source_id
              WHERE c.recorded_to IS NULL AND c.status <> 'proposed'),
  'rels', (SELECT coalesce(jsonb_agg(jsonb_build_object('ft', f.t, 'fl', f.l, 'tt', t.t, 'tl', t.l, 'rel', r.rel_type, 'role', r.role,
                 'url', s.url, 'hash', s.content_hash, 'status', r.status, 'by', r.decided_by, 'reason', r.decision_reason,
                 'kind', r.asserted_kind)), '[]')
             FROM core.relationship r JOIN ent f ON f.entity_id = r.from_entity JOIN ent t ON t.entity_id = r.to_entity
             LEFT JOIN bronze.source s ON s.source_id = r.source_id
            WHERE r.recorded_to IS NULL AND r.status <> 'proposed'),
  'merges', (SELECT coalesce(jsonb_agg(jsonb_build_object('t', d.entity_type, 'dup', d.label, 'into', k.label)), '[]')
               FROM core.entity d JOIN core.entity k ON k.entity_id = d.merged_into
              -- merges are replayed by label: skip one whose label also has a live record on dev (BJ re-created the
              -- design after the merge, e.g. Sabre 35 on Nov 26 21:00), or prod would merge the live one (found Nov 27)
              WHERE NOT EXISTS (SELECT 1 FROM core.entity l WHERE l.entity_type = d.entity_type AND l.label = d.label
                                AND l.merged_into IS NULL))
);
$FILE_TAG_7$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/curation/export.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_8$
-- DEV ONLY: Stripe SANDBOX price ids (account "Linkedin", test mode, created Nov 27, 2026). Placeholder prices:
-- Dossier 1 boat $29, 3-pack $69, Owner $3/month. Production gets its own live price ids (decision 71: prod starts empty).
UPDATE member.product SET stripe_price_id = 'price_1UgFbwEVQMCnjUgC7DMFpBW1' WHERE product = 'dossier_1';
UPDATE member.product SET stripe_price_id = 'price_1UgFcKEVQMCnjUgCpkx0FkZD' WHERE product = 'dossier_3';
UPDATE member.product SET stripe_price_id = 'price_1UgFcXEVQMCnjUgCOHiXzsWk' WHERE product = 'owner';
$FILE_TAG_8$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/dev/stripe_sandbox_prices.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_9$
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
$FILE_TAG_9$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000001_core_entities_changelog.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_10$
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
$FILE_TAG_10$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000002_core_claims_relationships.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_11$
-- The Nala Project: migration 3 — sources (bronze metadata), reference data, policies, attribute catalog seed
-- Raw files live in Azure Blob container "bronze"; this table holds their metadata and provenance.

CREATE TABLE bronze.source (
    source_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tag              text,                    -- short cite tag used in research files, e.g. 'WB', 'YW', 'LRY-1980'
    kind             text NOT NULL CHECK (kind IN ('builder','designer','press','broker','registry','archive',
                       'class_data','video','owner','curator','book','other')),
    url              text,
    title            text,
    publisher        text,
    published_on     date,
    fetched_at       timestamptz,
    content_hash     text,                    -- sha256 of the raw bytes in Blob
    blob_path        text,                    -- e.g. bronze/lloyds/1980/LRY_1980.txt
    http_status      int,
    policy_verdict   text,                    -- site_policy verdict at fetch time (decision 33/35)
    rights_note      text,                    -- 'facts only', 'link/embed only', 'licensed feed', 'public domain'
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (url, content_hash)
);
CREATE TRIGGER source_no_update BEFORE UPDATE OR DELETE ON bronze.source
  FOR EACH ROW EXECUTE FUNCTION core.forbid_change();   -- a re-fetch is a new row

ALTER TABLE core.change_log   ADD CONSTRAINT change_log_source_fk FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);
ALTER TABLE core.claim        ADD CONSTRAINT claim_source_fk      FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);
ALTER TABLE core.relationship ADD CONSTRAINT rel_source_fk        FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);

CREATE FUNCTION bronze.source_logged() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO core.change_log (event_type, source_id, actor, payload)
  VALUES ('source_captured', NEW.source_id, current_user,
          jsonb_build_object('kind', NEW.kind, 'url', NEW.url, 'hash', NEW.content_hash, 'verdict', NEW.policy_verdict));
  RETURN NEW;
END $$;
CREATE TRIGGER source_log AFTER INSERT ON bronze.source FOR EACH ROW EXECUTE FUNCTION bronze.source_logged();

-- ---------------------------------------------------------------------------
-- Reference data (curated by Bernard; decisions 23, 29, 30, 33-35)
-- ---------------------------------------------------------------------------
CREATE TABLE ref.banned_brand (
    brand     citext PRIMARY KEY,
    added_on  date NOT NULL DEFAULT current_date,
    added_by  text NOT NULL DEFAULT 'Bernard'
);
INSERT INTO ref.banned_brand (brand, added_on) VALUES
  ('Hunter','2026-11-25'),('Catalina','2026-11-25'),('Beneteau','2026-11-25'),('Jeanneau','2026-11-25'),('Bavaria','2026-11-25');

CREATE TABLE ref.origin_region (               -- decision 30: build-origin preference
    region_code  text PRIMARY KEY,
    rank         smallint NOT NULL,
    name         text NOT NULL,
    areas        text[] NOT NULL               -- US states / Canadian provinces / countries
);
INSERT INTO ref.origin_region VALUES
  ('NE',   1, 'Maine / New England',             ARRAY['ME','NH','VT','MA','RI','CT']),
  ('PNW',  1, 'Pacific Northwest',               ARRAY['WA','OR','BC']),
  ('US',   2, 'Rest of USA',                     ARRAY['US']),
  ('CA',   3, 'Rest of Canada',                  ARRAY['CA']),
  ('EU',   4, 'Europe',                          ARRAY['NL','DE','FI','SE','DK','NO','GB','FR','IT','ES']),
  ('ASIA', 5, 'Hong Kong (pre-1997) and Taiwan', ARRAY['HK','TW']);

CREATE TABLE ref.origin_override (              -- named builder boosts (only Bernard adds)
    brand    citext PRIMARY KEY,
    rank     smallint NOT NULL,
    reason   text,
    added_on date NOT NULL DEFAULT current_date
);
INSERT INTO ref.origin_override VALUES ('Tartan', 1, 'Maine boost (Bernard)', '2026-11-25');

CREATE TABLE ref.site_policy (                  -- decisions 33-35; tools/site_policy_check.py
    site            text PRIMARY KEY,
    firm            text,
    checked_on      date NOT NULL,
    robots          text,
    bot_protection  text,
    tos_url         text,
    tos_flags       text,
    verdict         text NOT NULL CHECK (verdict IN ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','GREEN_LICENSED')),
    reviewed_by     text
);

INSERT INTO ref.site_policy VALUES
  ('https://www.hinckleyyachts.com','Hinckley Yacht Brokerage','2026-11-25','allowed','no','https://www.hinckleyyachts.com/privacy-legal/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.sparkmanstephens.com','Sparkman & Stephens brokerage','2026-11-25','disallowed','no',NULL,NULL,'RED_ROBOTS','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.concordiaboats.com','Concordia Company brokerage','2026-11-25','allowed','no',NULL,'No terms of use on site (Squarespace; footer has contact only). robots allows. Facts only; ask first as a priority partner.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://brokerage.brooklinboatyard.com','Brooklin Boat Yard brokerage','2026-11-25','allowed','no',NULL,'No terms of use on brokerage site; robots allows. Facts only; ask first as a priority partner.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.wellingtonyachts.com','Wellington Yacht Partners','2026-11-25','allowed','no',NULL,'Only a privacy policy (no anti-automation clause); robots allows our crawler. Facts only; outreach draft pending.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.berthoninternational.com','Berthon USA (Berthon International)','2026-11-25','allowed','no',NULL,'No terms page found (common paths 404, none in footer); robots allows. Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://stoningtonyachtsales.com','Stonington Yacht Sales','2026-11-25','none (403)','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://ecys.com','East Coast Yacht Sales','2026-11-25','none (200)','no',NULL,'Privacy policy + website security statement only; no anti-automation clause; no robots.txt restrictions. Facts only. Note: plain curl TLS connection failed earlier; use a standard HTTP client.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.lymanmorse.com','Lyman-Morse brokerage','2026-11-25','none (403)','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.denisonyachtsales.com','Denison Yacht Sales','2026-11-25','allowed','no',NULL,'Acceptable Use Policy (Termly iframe): bans systematically retrieving data to compile a database/directory without written permission; bans robots, scrapers, data mining. Partnership only.','RED_TOS','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.worthavenueyachts.com','Worth Avenue Yachts','2026-11-25','allowed','no',NULL,'Website Terms of Use (/permissions-and-copyright/): personal non-commercial use only; bans robots/spiders/automatic devices AND manual monitoring/copying without written consent. Partnership only.','RED_TOS','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.unitedyacht.com','United Yacht Sales','2026-11-25','allowed','no','https://www.unitedyacht.com/terms/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.captainsmarket.com','Brewer Yacht Sales (now Captain''s Market)','2026-11-25','allowed','no','https://www.captainsmarket.com/terms',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://bluewateryachtsales.com','Blue Water Yacht Sales','2026-11-25','allowed','no','https://bluewateryachtsales.com/terms-of-use',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://artisanboatworks.com','Artisan Boatworks','2026-11-25','allowed','no','https://artisanboatworks.com/terms-conditions/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://sandemanyachtcompany.co.uk','Sandeman Yacht Company','2026-11-25','allowed','no',NULL,'No terms links on site (SPA); privacy policy only; robots allows. Outside launch region (watchlist).','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.nestseekers.com','Nest Seekers (Nest Yachts)','2026-11-25','allowed','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://mainemaritime.edu','Maine Maritime Academy donations','2026-11-25','allowed','no','https://mainemaritime.edu/privacy-policy-terms-and-conditions/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)');

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('name','{hull}','text',NULL,false,'Hull name in effect during valid_period'),
  ('former_name','{hull}','text',NULL,true,'Earlier names (ex-)'),
  ('hull_no','{hull}','text',NULL,false,'Builder hull number'),
  ('hin','{hull}','text',NULL,false,'Hull Identification Number'),
  ('official_number','{hull}','text',NULL,false,'USCG/registry official number (Lloyd''s O.N.)'),
  ('sail_number','{hull}','text',NULL,true,'Sail number(s)'),
  ('mmsi','{hull}','text',NULL,false,'MMSI'),
  ('call_sign','{hull}','text',NULL,false,'Radio call sign'),
  ('build_type','{hull}','text',NULL,false,'one_off | semi_custom_series | production | production_customized'),
  ('year_built','{hull}','number',NULL,false,'Year built/completed'),
  ('launched_on','{hull}','date',NULL,false,'Launch date'),
  ('build_country','{hull,party}','text',NULL,false,'ISO country of the yard that built the hull'),
  ('build_area','{hull,party}','text',NULL,false,'State/province (for origin rank)'),
  ('rig','{hull,design}','text',NULL,false,'sloop | cutter | yawl | ketch | schooner | cat'),
  ('keel_type','{hull,design}','text',NULL,false,'fin | full | keel_centerboard | pure_centerboard | bulb | lifting'),
  ('hull_material','{hull,design}','text',NULL,false,'frp | wood_cold_molded | wood_plank | aluminum | steel | ...'),
  ('construction_detail','{hull}','text',NULL,true,'e.g. ''aramid-fiber infused'', ''SCRIMP vinylester'', ''carvel mahogany on oak'''),
  ('loa_ft','{hull,design}','number','ft',false,'Length overall'),
  ('lwl_ft','{hull,design}','number','ft',false,'Waterline length'),
  ('beam_ft','{hull,design}','number','ft',false,'Beam'),
  ('draft_min_ft','{hull,design}','number','ft',false,'Draft (board up / minimum)'),
  ('draft_max_ft','{hull,design}','number','ft',false,'Draft (board down / maximum)'),
  ('air_draft_ft','{hull,design}','number','ft',false,'Air draft / bridge clearance'),
  ('displacement_lb','{hull,design}','number','lb',false,'Displacement'),
  ('ballast_lb','{hull,design}','number','lb',false,'Ballast'),
  ('sail_area_sqft','{hull,design}','number','sq ft',false,'Sail area (basis in claim.basis/note)'),
  ('engine','{hull}','json',NULL,false,'{make, model, hp, fuel, year}'),
  ('engine_hours','{hull}','number','h',false,'Engine hours as of valid date (observation)'),
  ('fuel_gal','{hull,design}','number','gal',false,'Fuel capacity'),
  ('water_gal','{hull,design}','number','gal',false,'Water capacity'),
  ('staterooms','{hull,design}','number',NULL,false,'Staterooms'),
  ('heads','{hull,design}','number',NULL,false,'Heads'),
  ('berths','{hull,design}','number',NULL,false,'Berths'),
  ('home_port','{hull}','text',NULL,false,'Home port (region-level for privacy)'),
  ('owner_type','{hull}','text',NULL,false,'private | institution | charity | company | syndicate (no names)'),
  ('flag_state','{hull}','text',NULL,false,'ISO flag state'),
  ('duty_status','{hull}','text',NULL,false,'us_duty_paid | foreign_duty_unpaid | unknown'),
  ('admission_tier','{hull,design}','number',NULL,false,'Pedigree tier 1-3 (ADMISSION_STANDARD)'),
  ('admission_status','{hull,design}','text',NULL,false,'admitted | rejected | pending | banned | provenance_only'),
  ('build_quality_flag','{hull}','text',NULL,false,'pro-reputable | pro-defunct | pro-poor-reputation (decision 26)'),
  ('restoration_level','{hull}','text',NULL,false,'original_maintained | restored | rebuilt | replica (decision 28)'),
  ('condition_grade','{hull}','text',NULL,false,'Graded only on expert evidence for traditional wood (decision 28)'),
  ('hull_type_tag','{hull,design}','text',NULL,true,'e.g. motorsailer, spirit_of_tradition, centerboarder'),
  ('design_name','{design}','text',NULL,false,'Design/model name'),
  ('design_number','{design}','text',NULL,false,'Designer''s design number'),
  ('design_year','{design}','number',NULL,false,'Year designed'),
  ('mark','{design}','text',NULL,false,'Mark/version (Custom, Mk II, Mk III)'),
  ('hulls_built','{design}','number',NULL,false,'Number of hulls built'),
  ('brand','{design,party}','text',NULL,false,'Brand name (checked against ref.banned_brand)'),
  ('party_name','{party}','text',NULL,false,'Person or firm name in effect during valid_period'),
  ('party_kind','{party}','text',NULL,false,'person | firm'),
  ('alias','{party}','text',NULL,true,'Other names / spellings (W.I.B. = William I. B.)'),
  ('born_on','{party}','date',NULL,false,'Person: born'),
  ('died_on','{party}','date',NULL,false,'Person: died'),
  ('founded_on','{party}','date',NULL,false,'Firm: founded'),
  ('closed_on','{party}','date',NULL,false,'Firm: closed'),
  ('nationality','{party}','text',NULL,false,'Person nationality / firm country'),
  ('party_status','{party}','text',NULL,false,'active | defunct | absorbed | renamed | retired'),
  ('party_role','{party}','text',NULL,true,'naval_architect | builder | refit_yard | broker | brokerage | surveyor | sailmaker | spar_maker | museum | association'),
  ('website','{party}','text',NULL,false,'Website'),
  ('location','{party,listing}','text',NULL,false,'City/region'),
  ('licence','{party}','json',NULL,true,'{authority, number, valid_to} for brokers'),
  ('specialty','{party}','text',NULL,true,'e.g. classic wood, Swans, Hinckleys'),
  ('ask_price','{listing}','json',NULL,false,'{amount, currency} during valid_period (price history via periods)'),
  ('listing_status','{listing}','text',NULL,false,'active | pending | sold | withdrawn | not_for_sale'),
  ('sale_terms','{listing}','text',NULL,false,'standard | lease_to_own | auction'),
  ('restriction','{listing}','text',NULL,false,'e.g. not for sale/charter to US residents in US waters'),
  ('platform_listing_id','{listing}','text',NULL,true,'e.g. YATCO:272424, YouTube:<id>'),
  ('listing_url','{listing}','text',NULL,true,'Appearance URLs'),
  ('event_name','{regatta,event}','text',NULL,false,'Name'),
  ('event_date','{regatta,event}','date',NULL,false,'Date'),
  ('result','{event}','text',NULL,false,'Result/placing'),
  ('collection_id','{archive}','text',NULL,false,'Archive collection id, e.g. SP-Coll-041'),
  ('coverage','{archive}','text',NULL,false,'What the archive covers'),
  ('media_url','{media_asset}','text',NULL,false,'Link/embed URL (decision 16: link-only for third-party)'),
  ('rights','{media_asset}','text',NULL,false,'owned | licensed | owner_permission | link_only');
$FILE_TAG_11$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000003_bronze_ref_seed.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_12$
-- The Nala Project: migration 4 — gold read model (ER-style views) and the Apache AGE graph
-- Gold is never written directly: it is computed from accepted, currently-believed claims/relationships.

-- Currently believed + accepted + valid today
CREATE VIEW gold.claim_current AS
SELECT c.*
  FROM core.claim c
  JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
 WHERE c.status = 'accepted' AND c.recorded_to IS NULL AND c.valid_period @> current_date;

CREATE VIEW gold.relationship_current AS
SELECT r.*
  FROM core.relationship r
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL AND r.valid_period @> current_date;

-- Parties: people and firms (naval architects, builders, yards, brokers, museums…)
CREATE VIEW gold.party AS
SELECT e.entity_id, e.label,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_name')   AS name,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_kind')   AS kind,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_status') AS status,
       max(c.value_text) FILTER (WHERE c.attribute = 'born_on')      AS born_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'died_on')      AS died_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'founded_on')   AS founded_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'closed_on')    AS closed_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'location')     AS location,
       max(c.value_text) FILTER (WHERE c.attribute = 'website')      AS website,
       string_agg(DISTINCT c.value_text, ', ') FILTER (WHERE c.attribute = 'party_role') AS roles
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'party' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

CREATE VIEW gold.design AS
SELECT e.entity_id, e.label,
       max(c.value_text) FILTER (WHERE c.attribute = 'design_name')   AS design_name,
       max(c.value_text) FILTER (WHERE c.attribute = 'design_number') AS design_number,
       max(c.value_num)  FILTER (WHERE c.attribute = 'design_year')   AS design_year,
       max(c.value_text) FILTER (WHERE c.attribute = 'mark')          AS mark,
       max(c.value_text) FILTER (WHERE c.attribute = 'brand')         AS brand,
       max(c.value_num)  FILTER (WHERE c.attribute = 'hulls_built')   AS hulls_built,
       (SELECT string_agg(p.name || COALESCE(' (' || r.role || ')', ''), '; ')
          FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.from_entity
         WHERE r.to_entity = e.entity_id AND r.rel_type = 'designed') AS designers
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

-- Hulls: the classic ER "hull" table, now a projection with sailing ratios and the business rules
CREATE VIEW gold.hull AS
WITH h AS (
  SELECT e.entity_id, e.label,
         max(c.value_text) FILTER (WHERE c.attribute = 'name')            AS name,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_type')      AS build_type,
         max(c.value_num)  FILTER (WHERE c.attribute = 'year_built')      AS year_built,
         max(c.value_text) FILTER (WHERE c.attribute = 'launched_on')     AS launched_on,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_country')   AS build_country,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_area')      AS build_area,
         max(c.value_text) FILTER (WHERE c.attribute = 'rig')             AS rig,
         max(c.value_text) FILTER (WHERE c.attribute = 'keel_type')       AS keel_type,
         max(c.value_text) FILTER (WHERE c.attribute = 'hull_material')   AS hull_material,
         max(c.value_num)  FILTER (WHERE c.attribute = 'loa_ft')          AS loa_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'lwl_ft')          AS lwl_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'beam_ft')         AS beam_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'draft_min_ft')    AS draft_min_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'draft_max_ft')    AS draft_max_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'displacement_lb') AS displacement_lb,
         max(c.value_num)  FILTER (WHERE c.attribute = 'ballast_lb')      AS ballast_lb,
         max(c.value_num)  FILTER (WHERE c.attribute = 'sail_area_sqft')  AS sail_area_sqft,
         max(c.value_text) FILTER (WHERE c.attribute = 'home_port')       AS home_port,
         max(c.value_num)  FILTER (WHERE c.attribute = 'admission_tier')  AS admission_tier,
         max(c.value_text) FILTER (WHERE c.attribute = 'admission_status') AS admission_status,
         max(c.value_text) FILTER (WHERE c.attribute = 'restoration_level') AS restoration_level,
         string_agg(DISTINCT c.value_text, '; ') FILTER (WHERE c.attribute = 'construction_detail') AS construction_detail
    FROM core.entity e
    LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
   WHERE e.entity_type = 'hull' AND e.merged_into IS NULL
   GROUP BY e.entity_id, e.label
)
SELECT h.*,
       d.design_name, d.mark, d.brand, d.designers,
       (SELECT string_agg(p.name, '; ') FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.to_entity
         WHERE r.from_entity = h.entity_id AND r.rel_type = 'hull_built_by') AS builders,
       -- sailing ratios (SPECS_AND_RATINGS)
       round(1.34 * sqrt(h.lwl_ft), 2)                                              AS hull_speed_kn,
       round((h.displacement_lb / 2240.0) / power(h.lwl_ft / 100.0, 3))             AS d_l,
       round(h.sail_area_sqft / power(h.displacement_lb / 64.0, 2.0/3), 1)          AS sa_d,
       round(h.beam_ft / power(h.displacement_lb / 64.0, 1.0/3), 2)                 AS csf,
       round(h.displacement_lb / (0.65 * (0.7*h.lwl_ft + 0.3*h.loa_ft) * power(h.beam_ft, 4.0/3)), 1) AS comfort_ratio,
       -- business rules
       COALESCE(oo.rank, orr.rank)                                                  AS origin_rank,     -- decision 30
       NOT (h.build_country = 'CN' OR (h.build_country = 'HK' AND COALESCE(h.year_built, 9999) >= 1997)) AS origin_in_scope, -- decisions 7, 29
       (bb.brand IS NOT NULL)                                                       AS banned_brand      -- decision 23
  FROM h
  LEFT JOIN LATERAL (SELECT r.to_entity FROM gold.relationship_current r
                      WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' LIMIT 1) di ON true
  LEFT JOIN gold.design d ON d.entity_id = di.to_entity
  LEFT JOIN ref.origin_override oo ON oo.brand = d.brand
  LEFT JOIN LATERAL (SELECT min(o.rank) AS rank FROM ref.origin_region o
                      WHERE COALESCE(h.build_area, h.build_country) = ANY (o.areas)
                         OR h.build_country = ANY (o.areas)) orr ON true
  LEFT JOIN ref.banned_brand bb ON bb.brand = d.brand;

CREATE VIEW gold.listing AS
SELECT e.entity_id, e.label,
       (array_agg(c.value) FILTER (WHERE c.attribute = 'ask_price'))[1] AS ask_price,
       max(c.value_text) FILTER (WHERE c.attribute = 'listing_status') AS listing_status,
       max(c.value_text) FILTER (WHERE c.attribute = 'location')       AS location,
       max(c.value_text) FILTER (WHERE c.attribute = 'restriction')    AS restriction,
       (SELECT hh.name FROM gold.relationship_current r JOIN gold.hull hh ON hh.entity_id = r.to_entity
         WHERE r.from_entity = e.entity_id AND r.rel_type = 'listing_of' LIMIT 1) AS hull_name,
       (SELECT string_agg(p.name, '; ') FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.to_entity
         WHERE r.from_entity = e.entity_id AND r.rel_type = 'listed_by') AS brokers
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'listing' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

-- Lineage: who worked where, who designed what (human-readable edges)
CREATE VIEW gold.lineage AS
SELECT r.rel_id, fe.label AS from_label, r.rel_type, r.role, te.label AS to_label,
       lower(r.valid_period) AS valid_from, upper(r.valid_period) AS valid_to, r.confidence
  FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity
  JOIN core.entity te ON te.entity_id = r.to_entity
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL;

-- Curator queue: everything waiting for Bernard (CURATION_USE_CASES)
CREATE VIEW gold.curator_queue AS
SELECT 'claim' AS item, c.claim_id AS id, e.label, c.attribute AS what, c.value_text AS value,
       c.confidence, c.evidence_type, c.locator, s.tag AS source, c.recorded_from AS since,
       (SELECT count(*) FROM core.claim o
         WHERE o.entity_id = c.entity_id AND o.attribute = c.attribute AND o.claim_id <> c.claim_id
           AND o.recorded_to IS NULL AND o.status IN ('proposed','accepted','disputed')
           AND o.valid_period && c.valid_period AND o.value <> c.value AND NOT c.multi_valued) AS conflicts
  FROM core.claim c
  JOIN core.entity e ON e.entity_id = c.entity_id
  LEFT JOIN bronze.source s ON s.source_id = c.source_id
 WHERE c.recorded_to IS NULL AND c.status IN ('proposed','disputed')
UNION ALL
SELECT 'relationship', r.rel_id, fe.label, r.rel_type || COALESCE(' (' || r.role || ')', ''), te.label,
       r.confidence, NULL, r.locator, s.tag, r.recorded_from, 0
  FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity
  JOIN core.entity te ON te.entity_id = r.to_entity
  LEFT JOIN bronze.source s ON s.source_id = r.source_id
 WHERE r.recorded_to IS NULL AND r.status IN ('proposed','disputed');

-- ---------------------------------------------------------------------------
-- Apache AGE graph "nala": rebuilt from gold (derived data, safe to drop and recreate)
-- ---------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS age;

CREATE FUNCTION core.rebuild_graph() RETURNS text
LANGUAGE plpgsql
SET search_path = ag_catalog, core, public
AS $fn$
DECLARE r record; nv int := 0; ne int := 0;
BEGIN
  IF EXISTS (SELECT 1 FROM ag_catalog.ag_graph WHERE name = 'nala') THEN
    PERFORM ag_catalog.drop_graph('nala', true);
  END IF;
  PERFORM ag_catalog.create_graph('nala');
  FOR r IN SELECT entity_id, entity_type, label FROM core.entity WHERE merged_into IS NULL LOOP
    EXECUTE format($q$SELECT * FROM ag_catalog.cypher('nala', $c$ CREATE (:%s {id: %s, label: %s}) $c$) AS (v ag_catalog.agtype)$q$,
                   initcap(replace(r.entity_type, '_', '')), to_json(r.entity_id::text)::text, to_json(r.label)::text);
    nv := nv + 1;
  END LOOP;
  FOR r IN SELECT from_entity, to_entity, rel_type, COALESCE(role, '') AS role FROM gold.relationship_current LOOP
    EXECUTE format($q$SELECT * FROM ag_catalog.cypher('nala', $c$ MATCH (a {id: %s}), (b {id: %s}) CREATE (a)-[:%s {role: %s}]->(b) $c$) AS (e ag_catalog.agtype)$q$,
                   to_json(r.from_entity::text)::text, to_json(r.to_entity::text)::text, upper(r.rel_type), to_json(r.role)::text);
    ne := ne + 1;
  END LOOP;
  INSERT INTO core.change_log (event_type, actor, actor_kind, payload)
  VALUES ('graph_rebuilt', current_user, 'system', jsonb_build_object('vertices', nv, 'edges', ne));
  RETURN format('graph nala rebuilt: %s vertices, %s edges', nv, ne);
END $fn$;
$FILE_TAG_12$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000004_gold_views_graph.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_13$
-- The Nala Project: migration 5 — yards: the "three-body problem" (builders / repair-restoration-refit yards / both)
-- Principle: a yard's role is defined per hull and per period by the RELATIONSHIP (what it did to which hull, when),
-- not by a fixed type on the yard. A yard is one party with capabilities that change over time.

-- 1. Job-type edges between a hull and a yard (plus storage and survey)
ALTER TABLE core.relationship DROP CONSTRAINT relationship_rel_type_check;
ALTER TABLE core.relationship ADD CONSTRAINT relationship_rel_type_check CHECK (rel_type IN (
  'worked_at','apprenticed_under','principal_of','founded','partner_of','family_of',
  'successor_of','acquired','renamed_to','member_of',
  'designed','derived_from','instance_of_design','built_by','hull_built_by','refit_by',
  'listing_of','listed_by','sold_through','archived_at','raced_in','same_as_candidate',
  -- new in migration 5:
  'hull_completed_by',   -- hull molded at one yard, finished at another (Little Harbor: Taiwan hull, US finish)
  'restored_by',         -- major restoration (decision 28 restoration ladder)
  'rebuilt_by',          -- rebuild (>50% structure new)
  'repaired_by',         -- incident / damage repair
  'repowered_by',        -- engine replacement
  're_rigged_by',        -- spars/rigging replaced
  'maintained_by',       -- routine service relationship (seasonal)
  'stored_at',           -- winter / indoor storage
  'surveyed_by'          -- surveyor (wood authority evidence, decision 28)
));

-- 2. Yard capabilities and facilities (multi-valued where a yard does several things; dated by valid_period)
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('yard_capability',  '{party}', 'text',   NULL,   true,  'build_composite | build_wood | build_metal | restoration_wood | restoration_composite | refit | repair | repower | rigging | paint_varnish | storage_indoor | storage_outdoor | brokerage | design_office'),
  ('yard_material',    '{party}', 'text',   NULL,   true,  'Materials the yard works in: frp | wood_cold_molded | wood_plank | aluminum | steel'),
  ('max_loa_ft',       '{party}', 'number', 'ft',   false, 'Largest hull the yard can haul/build'),
  ('travel_lift_tons', '{party}', 'number', 't',    false, 'Travel-lift capacity'),
  ('covered_sheds',    '{party}', 'boolean',NULL,   false, 'Has covered/heated sheds for restoration and storage'),
  ('wood_authority',   '{party}', 'boolean',NULL,   false, 'Counts as a recognized wood authority for condition grades (decision 28); Bernard sets this')
ON CONFLICT (attribute) DO NOTHING;

-- 3. Read model: every job a yard has done, by hull and period
CREATE VIEW gold.yard_jobs AS
SELECT p.entity_id AS yard_id, p.name AS yard, r.rel_type AS job, h.name AS hull, h.label AS hull_label,
       lower(r.valid_period) AS job_from, upper(r.valid_period) AS job_to, r.role, r.confidence
  FROM core.relationship r                       -- full job HISTORY: accepted + still believed, any valid period
  JOIN gold.party p ON p.entity_id = r.to_entity
  JOIN gold.hull  h ON h.entity_id = r.from_entity
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL
   AND r.rel_type IN ('hull_built_by','hull_completed_by','refit_by','restored_by','rebuilt_by','repaired_by',
                      'repowered_by','re_rigged_by','maintained_by','stored_at','surveyed_by');

-- A yard profile: capabilities now + counts of each job type it has done
CREATE VIEW gold.yard AS
SELECT p.entity_id, p.name, p.location, p.status,
       (SELECT string_agg(DISTINCT c.value_text, ', ') FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'yard_capability') AS capabilities,
       (SELECT string_agg(DISTINCT c.value_text, ', ') FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'yard_material')   AS materials,
       (SELECT bool_or((c.value #>> '{}')::boolean) FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'wood_authority')  AS wood_authority,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('hull_built_by','hull_completed_by')) AS hulls_built,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('restored_by','rebuilt_by'))           AS restorations,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('refit_by','repaired_by','repowered_by','re_rigged_by')) AS refits_repairs
  FROM gold.party p
 WHERE EXISTS (SELECT 1 FROM gold.claim_current c WHERE c.entity_id = p.entity_id AND c.attribute IN ('yard_capability'))
    OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.status = 'accepted' AND r.recorded_to IS NULL
                AND r.rel_type IN ('hull_built_by','hull_completed_by','refit_by','restored_by','rebuilt_by','repaired_by','repowered_by','re_rigged_by','maintained_by','stored_at'));

-- ---------------------------------------------------------------------------
-- 4. Storage and preventive maintenance (Bernard: "storage yard is a big deal")
--    The best yards have climate-controlled barns and expert techs doing the PM that makes a 40-year-old boat worth considering.
--    Storage is recorded per hull per season as a 'stored_at' relationship whose ROLE is the storage type;
--    the yard's PM program is a 'maintained_by' relationship with role 'pm_program'.
-- ---------------------------------------------------------------------------
CREATE TABLE ref.storage_type (
    storage_type  text PRIMARY KEY,
    care_weight   numeric NOT NULL,   -- 1.0 = best care
    description   text
);
INSERT INTO ref.storage_type VALUES
  ('indoor_climate_controlled', 1.00, 'Climate-controlled (temperature + humidity) barn'),
  ('indoor_heated',             0.85, 'Heated indoor shed'),
  ('indoor_unheated',           0.65, 'Unheated indoor shed / barn'),
  ('covered_outdoor',           0.40, 'Outdoor under a frame cover / roof'),
  ('shrink_wrapped_outdoor',    0.30, 'Outdoor, shrink-wrapped'),
  ('uncovered_outdoor',         0.10, 'Outdoor, uncovered'),
  ('in_water',                  0.20, 'Kept in the water over winter');

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('storage_type_offered',      '{party}', 'text',    NULL,    true,  'Storage the yard offers (ref.storage_type)'),
  ('indoor_capacity_boats',     '{party}', 'number',  'boats', false, 'Indoor storage capacity'),
  ('pm_program',                '{party}', 'boolean', NULL,    false, 'Yard runs a documented preventive-maintenance program'),
  ('certified_techs',           '{party}', 'number',  NULL,    false, 'ABYC-certified (or equivalent) technicians on staff'),
  ('service_specialty',         '{party}', 'text',    NULL,    true,  'e.g. Hinckley factory service, wooden boats, rigging, systems')
ON CONFLICT (attribute) DO NOTHING;

-- Storage roles must be a known storage type
CREATE FUNCTION core.check_storage_role() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.rel_type = 'stored_at' AND NOT EXISTS (SELECT 1 FROM ref.storage_type s WHERE s.storage_type = NEW.role) THEN
    RAISE EXCEPTION 'stored_at needs role = a ref.storage_type (got %)', NEW.role;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER rel_storage_role BEFORE INSERT ON core.relationship
  FOR EACH ROW EXECUTE FUNCTION core.check_storage_role();

-- Care history: last 10 years of storage and PM per hull, plus a 0-100 care score
CREATE VIEW gold.hull_care AS
WITH yrs AS (
  SELECT h.entity_id, h.name, generate_series(extract(year FROM current_date)::int - 9,
                                              extract(year FROM current_date)::int) AS yr
    FROM gold.hull h
),
season AS (   -- storage type in effect for the winter starting in that year (Nov 1)
  SELECT y.entity_id, y.yr, r.role AS storage_type, st.care_weight, p.name AS yard,
         EXISTS (SELECT 1 FROM core.relationship m
                  WHERE m.from_entity = y.entity_id AND m.to_entity = r.to_entity AND m.rel_type = 'maintained_by'
                    AND m.status = 'accepted' AND m.recorded_to IS NULL
                    AND m.valid_period @> make_date(y.yr, 11, 1)) AS pm_by_same_yard
    FROM yrs y
    JOIN core.relationship r ON r.from_entity = y.entity_id AND r.rel_type = 'stored_at'
                            AND r.status = 'accepted' AND r.recorded_to IS NULL
                            AND r.valid_period @> make_date(y.yr, 11, 1)
    JOIN ref.storage_type st ON st.storage_type = r.role
    LEFT JOIN gold.party p ON p.entity_id = r.to_entity
)
SELECT h.entity_id, h.name,
       count(s.yr)                                                   AS winters_documented,      -- of the last 10
       count(s.yr) FILTER (WHERE s.storage_type LIKE 'indoor%')      AS winters_indoor,
       count(s.yr) FILTER (WHERE s.storage_type = 'indoor_climate_controlled') AS winters_climate_controlled,
       count(s.yr) FILTER (WHERE s.pm_by_same_yard)                  AS winters_with_pm,
       (SELECT s2.yard FROM season s2 WHERE s2.entity_id = h.entity_id ORDER BY s2.yr DESC LIMIT 1) AS latest_yard,
       -- care score: storage quality (70%) + PM coverage (30%), over 10 winters; undocumented winters score 0
       round(100 * (0.7 * COALESCE(sum(s.care_weight), 0) / 10
                  + 0.3 * count(s.yr) FILTER (WHERE s.pm_by_same_yard) / 10.0))  AS care_score
  FROM gold.hull h
  LEFT JOIN season s ON s.entity_id = h.entity_id
 GROUP BY h.entity_id, h.name;
$FILE_TAG_13$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000005_yard_roles.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_14$
-- The Nala Project: migration 6 — Hinckley brokerage moved to its own domain (decision 39).
-- New site = new policy check (decision 35). Verdict confirmed by Bernard 2026-11-25.
INSERT INTO ref.site_policy VALUES
  ('https://hinckleybrokerage.com','Hinckley Yacht Brokerage (brokerage site)','2026-11-25',
   'allowed (only /wp-admin/ blocked)','no (Cloudflare video only)','https://hinckleybrokerage.com/privacy-legal/',
   'No anti-automation clause. YachtBroker (IYBA) platform: licensed feed is the green path. Facts only.',
   'YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)');
$FILE_TAG_14$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000006_site_policy_hinckley_brokerage.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_15$
-- The Nala Project: migration 7 — archives (decision 41).
-- Catalog facts only (what is held where); never plans or images.
-- Adds verdict RED_BOT (site puts a bot wall / challenge in front of us) and 13 archive site verdicts (Maine Maritime already YELLOW_OK from migration 3).
-- Yellow verdicts confirmed by Bernard 2026-11-25.
ALTER TABLE ref.site_policy DROP CONSTRAINT site_policy_verdict_check;
ALTER TABLE ref.site_policy ADD CONSTRAINT site_policy_verdict_check CHECK (verdict IN
  ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','RED_BOT','GREEN_LICENSED'));

INSERT INTO ref.site_policy VALUES
  ('https://research.mysticseaport.org','Mystic Seaport research site','2026-11-25','allowed (only /wp-admin/ blocked)','no','https://mysticseaport.org/privacy-policy/','Privacy policy only; no anti-automation clause. Catalog facts only, no plans/images (S&S dispute).','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archivesspace.mysticseaport.org','Mystic Seaport ArchivesSpace','2026-11-25','allowed (all rules commented out)','no','https://mysticseaport.org/privacy-policy/','Finding aids (SP-Coll-041 S&S). Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://library.mysticseaport.org','Mystic Seaport library','2026-11-25','allowed (only /wp-admin/ blocked)','no','https://mysticseaport.org/privacy-policy/','Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archivesspace.mit.edu','MIT Libraries ArchivesSpace','2026-11-25','allowed with crawl-delay 35 and wildcard disallows','no','https://libraries.mit.edu/research-support/notices/copyright-notify/','Copyright notice only. Honor 35 s delay.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://mitmuseum.mit.edu','MIT Museum collections','2026-11-25','not readable (429)','yes (Vercel security checkpoint)',NULL,'Bot wall; manual only.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://www.pem.org','Peabody Essex Museum','2026-11-25','allowed','no','https://www.pem.org/terms-of-use','Bans copying by robot, scraper or crawler; personal non-commercial use only. Manual or WorldCat only.','RED_TOS','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://pem.quartexcollections.com','PEM digital collections','2026-11-25','not readable (403)','yes (403 to bots)',NULL,'Blocked.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://hollisarchives.lib.harvard.edu','Harvard HOLLIS archives','2026-11-25','not readable (202)','yes (AWS WAF challenge)',NULL,'Bot wall; manual only.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://www.maritime.edu','Massachusetts Maritime Academy','2026-11-25','allowed (Drupal system paths blocked)','no','https://www.maritime.edu/terms-of-service','No automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.sunymaritime.edu','SUNY Maritime College','2026-11-25','allowed (Drupal system paths blocked)','no',NULL,'No site terms found.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://maritimemuseum.novascotia.ca','Maritime Museum of the Atlantic','2026-11-25','allowed except /search/ and admin','no','https://novascotia.ca/terms/','NS government terms, no automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archives.novascotia.ca','Nova Scotia Archives','2026-11-25','no robots.txt (allowed)','no','https://novascotia.ca/terms/','NS government terms, no automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://mha.mun.ca','Memorial University Maritime History Archive','2026-11-25','not reachable (timeout)','unknown',NULL,'Recheck before any use.','REVIEW','Claude automated check 2026-11-25 (blocked; no override)');
$FILE_TAG_15$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000007_site_policy_archives.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_16$
-- The Nala Project: migration 8 — clubs, races, rating rules, owner associations (decision 42).
-- Boat-to-org facts only; never owner names (CCA profile Ownership field is dropped).
-- 17 site verdicts; Yellow verdicts confirmed by Bernard 2026-11-25.
INSERT INTO ref.site_policy VALUES
  ('https://cruisingclub.org','Cruising Club of America','2026-11-25','allowed (Drupal system paths blocked)','no','https://cruisingclub.org/privacy','Privacy only; no automation clause. Never store the profile Ownership field.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://bermudarace.com','Newport Bermuda Race','2026-11-25','allowed (wp-admin, form uploads blocked)','no','https://bermudarace.com/privacy-policy/','No automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://sorcsailing.org','Southern Ocean Racing Conference','2026-11-25','allowed (Squarespace system paths blocked)','no (reCAPTCHA on forms only)',NULL,'No terms page.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://orc.org','Offshore Racing Congress (ORC)','2026-11-25','allowed','no','https://orc.org/offshore-racing-congress---website-terms-of-use','Bans robots, scrapers and bulk certificate collection; personal non-commercial use.','RED_TOS','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://stormtrysail.org','Storm Trysail Club','2026-11-25','allowed with crawl-delay 600','no',NULL,'No terms page. Honor 600 s delay.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://nyyc.org','New York Yacht Club','2026-11-25','allowed','Cloudflare scripts (passive)','https://nyyc.org/terms-of-use','Bans robots/spiders to harvest; personal non-commercial use.','RED_TOS','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://issuu.com','Issuu (CCA yearbooks)','2026-11-25','partly blocked','yes (captcha)','https://issuu.com/legal/terms','Bans data mining and scraping; personal non-commercial reading only.','RED_TOS','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://sparkmanstephens.org','Sparkman & Stephens Association','2026-11-25','allowed (Squarespace system paths blocked)','no (reCAPTCHA on forms only)',NULL,'No terms page.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.nautorswan.com','Nautor''s Swan / ClubSwan','2026-11-25','allowed (wp-admin, old site blocked)','no (reCAPTCHA on forms only)','https://www.nautorswan.com/privacy/','Privacy only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://classicsailboats.org','Classic Yacht Register of Heritage','2026-11-25','allowed','no (reCAPTCHA on forms only)','https://classicsailboats.org/privacy-policy/','Privacy only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://classicyachtinfo.org','Classic Yacht Association register','2026-11-25','allowed with crawl-delay 10','no',NULL,'No terms page.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.classicyachts.org','Classic Yacht Owners Association','2026-11-25','allowed with crawl-delay 600','no (reCAPTCHA on forms only)',NULL,'No terms page. Honor 600 s delay.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://thesailingmuseum.org','The Sailing Museum','2026-11-25','allowed','no','https://thesailingmuseum.org/privacy-policy/','Privacy only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://herreshoff.org','Herreshoff Marine Museum','2026-11-25','allowed','no','https://herreshoff.org/privacy-policy-2/','Privacy only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://yachtscoring.com','Yachtscoring','2026-11-25','allowed','no',NULL,'No terms page found (script-driven app).','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('http://www.allmywebs.com','Chesapeake Bay Bermuda 40 Association (old site)','2026-11-25','not reachable','unknown',NULL,'Recheck before use.','REVIEW','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://designerseries.org','Herreshoff Designer Series','2026-11-25','not reachable','unknown',NULL,'Recheck before use.','REVIEW','Claude automated check 2026-11-25 (blocked; no override)');
$FILE_TAG_16$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261125000008_site_policy_orgs.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_17$
-- The Nala Project: migration 9 — banned brand: Island Packet (BJ, Nov 26, 2026; ADMISSION_STANDARD §2 rule 4)
-- Mass-produced, heavy and slow cruisers built around big cabins, not sailing pedigree.
INSERT INTO ref.banned_brand (brand, added_on, added_by) VALUES ('Island Packet', '2026-11-26', 'BJ');
$FILE_TAG_17$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000009_ban_island_packet.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_18$
-- The Nala Project: migration 10 — ref.name_alias: name on a page -> canonical party name (BJ, Nov 26, 2026; decision 47)
-- Curated lookup used by the collector before entities exist ("Chuck Paine" = "C.W. Paine" = "C. W. Paine").
-- The raw name on the page is always kept as the source fact; this table only says which party it means.
-- status: proposed (Claude) -> confirmed (BJ) | ambiguous (depends on the boat: the curator decides per hull)
-- A name NOT in this table is never guessed: it goes to the curator queue.
CREATE TABLE ref.name_alias (
    kind          text   NOT NULL CHECK (kind IN ('designer','builder')),
    alias         citext NOT NULL,                 -- exactly as seen on pages (case-insensitive)
    canonical     text[] NOT NULL CHECK (cardinality(canonical) >= 1),   -- 2+ names = a co-design
    status        text   NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','confirmed','ambiguous')),
    note          text,
    added_on      date   NOT NULL DEFAULT current_date,
    confirmed_by  text,                            -- only BJ confirms
    confirmed_on  date,
    PRIMARY KEY (kind, alias),
    CHECK ((status = 'confirmed') = (confirmed_by IS NOT NULL))
);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  -- designers
  ('designer','Chuck Paine',                '{Chuck Paine}',              'proposed', 'Charles W. Paine'),
  ('designer','C.W. Paine',                 '{Chuck Paine}',              'proposed', NULL),
  ('designer','C. W. Paine',                '{Chuck Paine}',              'proposed', NULL),
  ('designer','Chuck Paine and Tom Morris', '{Chuck Paine,Tom Morris}',   'proposed', 'Co-design (Morris 45)'),
  ('designer','McCurdy & Rhodes',           '{McCurdy & Rhodes}',         'proposed', 'Firm'),
  ('designer','McCurdy and Rhodes',         '{McCurdy & Rhodes}',         'proposed', NULL),
  ('designer','Sparkman & Stephens',        '{Sparkman & Stephens}',      'proposed', 'Firm'),
  ('designer','Ted Hood Design Group',      '{Ted Hood Design Group}',    'proposed', 'Firm; principal: Ted Hood (link as principal_of, not merged)'),
  ('designer','Bill Tripp',                 '{Bill Tripp Jr.}',           'ambiguous','Bill Tripp Jr. (B-40 designer, d. 1971) vs his son Bill Tripp III: decide per boat by design year'),
  ('designer','Tripp',                      '{Bill Tripp Jr.}',           'ambiguous','Same as Bill Tripp; on a Bermuda 40 it is Jr.'),
  -- builders
  ('builder', 'Hinckley Yachts',            '{Hinckley}',                 'proposed', 'The Hinckley Company'),
  ('builder', 'Hinckley',                   '{Hinckley}',                 'proposed', NULL),
  ('builder', 'Morris Yachts',              '{Morris Yachts}',            'proposed', NULL),
  ('builder', 'Morris',                     '{Morris Yachts}',            'proposed', NULL);
$FILE_TAG_18$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000010_name_alias.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_19$
-- The Nala Project: migration 11 — BJ confirms 12 ref.name_alias rows (Nov 26, 2026: "Confirm all 12").
-- The 2 Tripp rows stay 'ambiguous' (Bill Tripp Jr. vs III: decided per boat).
UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND alias NOT IN ('Bill Tripp', 'Tripp');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 12 THEN
    RAISE EXCEPTION 'expected 12 confirmed rows';
  END IF;
END $$;
$FILE_TAG_19$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000011_confirm_name_aliases.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_20$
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
$FILE_TAG_20$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000012_lookups_and_members.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_21$
-- The Nala Project: migration 13 — proposed ref.name_alias rows for names the first load could not link (Nov 26, 2026).
-- All 'proposed': BJ confirms. Tripp stays ambiguous (migration 10).
INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  ('designer','Ted Gozzard',          '{Ted Gozzard}',          'proposed', 'Gozzard 37A'),
  ('designer','Van de Stadt',         '{Van de Stadt}',         'proposed', 'E.G. van de Stadt / Van de Stadt Design (Samoa 47): person vs firm to check'),
  ('designer','Hank Hinckley',        '{Hank Hinckley}',        'proposed', 'OC42; Henry R. Hinckley''s son? to verify'),
  ('builder', 'Gozzard Yachts',       '{Gozzard Yachts}',       'proposed', NULL),
  ('builder', 'Kanter Yachts',        '{Kanter Yachts}',        'proposed', 'Bougainvillea 62'),
  ('builder', 'Shannon',              '{Shannon Yachts}',       'proposed', 'Shannon 47/52'),
  ('builder', 'Ocean Cruising Yachts','{Ocean Cruising Yachts}','proposed', 'Builder of the Hank Hinckley OC42 (to verify)');
$FILE_TAG_21$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000013_more_name_aliases.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_22$
-- The Nala Project: migration 14 — BJ confirms the 7 aliases from migration 13 (Nov 26, 2026: "Yes, do that first").
UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND alias IN ('Ted Gozzard','Van de Stadt','Hank Hinckley','Gozzard Yachts','Kanter Yachts','Shannon','Ocean Cruising Yachts');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 19 THEN
    RAISE EXCEPTION 'expected 19 confirmed rows';
  END IF;
END $$;
$FILE_TAG_22$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000014_confirm_more_aliases.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_23$
-- The Nala Project: migration 15 — gold.brokerage (BJ Nov 26, 2026: "do we need a brokerage view?" -> yes)
-- A brokerage is a party with role 'brokerage' or that listings point to with `listed_by`.
-- Counts use ACCEPTED facts only (gold = what the curator has decided).
CREATE VIEW gold.brokerage AS
WITH l AS (   -- each accepted listing of each brokerage
  SELECT r.to_entity AS broker_id, r.from_entity AS listing_id
    FROM gold.relationship_current r
   WHERE r.rel_type = 'listed_by'
)
SELECT p.entity_id, p.name, p.location, p.website,
       (SELECT count(*) FROM l WHERE l.broker_id = p.entity_id) AS listings,
       (SELECT count(*) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'listing_status' AND c.value_text = 'active') AS active,
       (SELECT count(*) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'listing_status' AND c.value_text = 'sold') AS sold,
       (SELECT min((c.value ->> 'amount')::numeric) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'ask_price') AS lowest_ask,
       (SELECT max((c.value ->> 'amount')::numeric) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'ask_price') AS highest_ask,
       (SELECT count(DISTINCT d.to_entity) FROM l
          JOIN gold.relationship_current h ON h.from_entity = l.listing_id AND h.rel_type = 'listing_of'
          JOIN gold.relationship_current d ON d.from_entity = h.to_entity AND d.rel_type = 'instance_of_design'
         WHERE l.broker_id = p.entity_id) AS designs_carried
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'brokerage')
    OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'listed_by'
                AND r.recorded_to IS NULL AND r.status <> 'rejected');
$FILE_TAG_23$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000015_brokerage_view.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_24$
-- The Nala Project: migration 16 — proposed builder aliases seen on Wellington Yacht Partners pages (Nov 26, 2026).
-- All 'proposed': BJ confirms. Variants map to one builder (Lyman Morse = Lyman-Morse; Oyster = Oyster Yachts; Alerion = Alerion Yachts).
INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  ('builder','Little Harbor',            '{Little Harbor}',            'proposed', 'Ted Hood; hulls built in Taiwan, finished in the US (hull_completed_by)'),
  ('builder','Hylas',                    '{Hylas}',                    'proposed', 'Built by Queen Long Marine, Taiwan (to verify)'),
  ('builder','Palmer Johnson',           '{Palmer Johnson}',           'proposed', 'Alden-designed 78'),
  ('builder','Knud Reimers',             '{Knud Reimers}',             'proposed', 'Knud H. Reimers is the designer; builder of the SK22 to verify'),
  ('builder','Bristol Boatyard',         '{Bristol Boatyard}',         'proposed', NULL),
  ('builder','Royal Huisman',            '{Royal Huisman}',            'proposed', NULL),
  ('builder','Lyman Morse',              '{Lyman-Morse}',              'proposed', 'Spelling variant'),
  ('builder','Lyman-Morse',              '{Lyman-Morse}',              'proposed', NULL),
  ('builder','Ta Shing Yacht Building',  '{Ta Shing}',                 'proposed', 'Taswell builder (Taiwan)'),
  ('builder','Sabre Yachts',             '{Sabre Yachts}',             'proposed', NULL),
  ('builder','Green Marine',             '{Green Marine}',             'proposed', NULL),
  ('builder','Oyster Yachts',            '{Oyster Yachts}',            'proposed', NULL),
  ('builder','Oyster',                   '{Oyster Yachts}',            'proposed', 'Short form'),
  ('builder','Passport',                 '{Passport Yachts}',          'proposed', NULL),
  ('builder','Alerion Yachts',           '{Alerion Yachts}',           'proposed', NULL),
  ('builder','Alerion',                  '{Alerion Yachts}',           'proposed', 'Short form'),
  ('builder','Gunboat',                  '{Gunboat}',                  'proposed', NULL),
  ('builder','Artisan Boatworks',        '{Artisan Boatworks}',        'proposed', NULL)
ON CONFLICT (kind, alias) DO NOTHING;
$FILE_TAG_24$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000016_wellington_aliases.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_25$
-- The Nala Project: migration 17 — BJ confirms the Wellington builder aliases from migration 16 (Nov 26, 2026: "agree all questions").
-- Knud Reimers is a designer, not a builder: marked ambiguous, never linked as a builder.
-- Hylas and Little Harbor are confirmed as brand-builder names; the actual yards (Queen Long; Taiwan hulls) wait for sources.
UPDATE ref.name_alias
   SET status = 'ambiguous',
       note = 'Knud H. Reimers is the DESIGNER; builder of the SK22 unknown. Do not link as builder.'
 WHERE kind = 'builder' AND alias = 'Knud Reimers' AND status = 'proposed';

UPDATE ref.name_alias
   SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE kind = 'builder' AND status = 'proposed'
   AND alias IN ('Little Harbor','Hylas','Palmer Johnson','Bristol Boatyard','Royal Huisman',
                 'Lyman Morse','Lyman-Morse','Ta Shing Yacht Building','Sabre Yachts','Green Marine',
                 'Oyster Yachts','Oyster','Passport','Alerion Yachts','Alerion','Gunboat','Artisan Boatworks');

DO $$ BEGIN
  IF (SELECT count(*) FROM ref.name_alias WHERE status = 'confirmed') <> 36 THEN
    RAISE EXCEPTION 'expected 36 confirmed rows';
  END IF;
END $$;
$FILE_TAG_25$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000017_confirm_wellington_aliases.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_26$
-- The Nala Project: migration 18 — give the 36 Hinckley sources loaded before tags existed their cite tag (BJ Nov 26, 2026: "Yes, write it").
-- Tag = 'HYB-' + the YachtBroker ID at the end of the URL, e.g. .../gozzard-37a-1999-10162503/ -> HYB-10162503 (same as the loader).
-- bronze.source is append-only (decision 25). This ONE backfill switches the guard off, fills ONLY empty tags,
-- logs each change in core.change_log, and switches the guard back on, all in the same transaction.

ALTER TABLE bronze.source DISABLE TRIGGER source_no_update;

WITH t AS (
  UPDATE bronze.source
     SET tag = 'HYB-' || substring(url FROM '-([0-9]+)/?$')
   WHERE tag IS NULL
     AND url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%'
     AND substring(url FROM '-([0-9]+)/?$') IS NOT NULL
  RETURNING source_id, tag
)
INSERT INTO core.change_log (event_type, source_id, actor, payload)
SELECT 'source_tag_backfilled', source_id, current_user,
       jsonb_build_object('tag', tag, 'migration', 18, 'reason', 'tag column was empty when first loaded')
  FROM t;

ALTER TABLE bronze.source ENABLE TRIGGER source_no_update;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM bronze.source WHERE tag IS NULL AND url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%') THEN
    RAISE EXCEPTION 'some Hinckley sources still have no tag';
  END IF;
  -- the 36 is dev's Hinckley load; on an empty database (a production rebuild, decision 71) there is nothing to backfill
  IF EXISTS (SELECT 1 FROM bronze.source WHERE url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%')
     AND (SELECT count(*) FROM core.change_log WHERE event_type = 'source_tag_backfilled') <> 36 THEN
    RAISE EXCEPTION 'expected 36 tags backfilled';
  END IF;
END $$;
$FILE_TAG_26$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000018_backfill_hinckley_tags.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_27$
-- The Nala Project: migration 19 — US Coast Guard documented vessels (decision 53, BJ Nov 26, 2026).
-- Source: "Merchant Vessels of the United States" monthly file (www.dco.uscg.mil). Site policy: public information,
-- may be copied; bot protection blocks scripts, so BJ downloads the file BY HAND each month (RED_MANUAL).
-- PERSONAL OWNER DATA IS NEVER STORED: no person names, no addresses. Organization owners (LLC, corporation) ARE kept
-- (BJ Nov 26: an LLC + Delaware hailing port usually means a charter / tax-shelter boat = pedigree signal).

INSERT INTO ref.site_policy VALUES
  ('https://www.dco.uscg.mil','U.S. Coast Guard: Merchant Vessels of the United States','2026-11-26',
   'allowed (/Portals/ data files not disallowed)','yes (Akamai: scripted requests get 403)',
   'https://www.uscg.mil/disclaim/',
   'Public information, may be distributed or copied. Circumventing security features is prohibited: NO scripted download, ever. BJ downloads the monthly tab-separated file in his browser; the loader reads the saved copy only. Personal owner names/addresses removed by USCG since 2017; Nala keeps organization owners (LLC) and hailing port, never addresses.',
   'RED_MANUAL','Confirmed by BJ 2026-11-26 (Claude read site policy)')
ON CONFLICT (site) DO NOTHING;

-- One row per monthly file BJ loads
CREATE TABLE bronze.uscg_snapshot (
    snapshot     text PRIMARY KEY CHECK (snapshot ~ '^[0-9]{4}-[0-9]{2}$'),   -- '2026-11'
    file_name    text NOT NULL,
    sha256       text NOT NULL,
    rows_read    int  NOT NULL,
    rows_kept    int  NOT NULL,
    source_id    bigint REFERENCES bronze.source(source_id),
    loaded_at    timestamptz NOT NULL DEFAULT now(),
    loaded_by    text NOT NULL DEFAULT current_user
);

-- Vessel particulars (sail vessels and boats by builders Nala tracks) + organization owner only. No person or address columns.
CREATE TABLE bronze.uscg_vessel (
    snapshot            text NOT NULL REFERENCES bronze.uscg_snapshot(snapshot),
    vessel_id           text NOT NULL,          -- MISLE key (stable within USCG)
    official_number     text,
    vessel_name         text,
    call_sign           text,
    hull_number         text,                   -- builder's hull number
    hin                 text,
    service             text,
    length_ft           numeric,                -- REGISTERED (tonnage) length, not LOA
    breadth_ft          numeric,
    depth_ft            numeric,
    gross_ton           numeric,
    builder             text,
    shipyard            text,
    build_year          int,
    build_state         text,
    build_country       text,
    hailing_port        text,                   -- city on the transom (BJ: key to how the boat is used)
    hailing_port_state  text,
    owner_org_name      text,                   -- ONLY when the owner is an organization (LLC, charter firm). BJ Nov 26: keep.
    owner_org_type      text,                   -- e.g. 'Corporation', 'LLC'. Personal names are never stored.
    endorsements        text,                   -- e.g. 'Recreation' or 'Coastwise Unrestricted, Recreation' (coastwise = may carry paying passengers: charter signal)
    propulsion_type     text,
    hull_material       text,
    cod_status          text,
    PRIMARY KEY (snapshot, vessel_id)
);
CREATE INDEX uscg_vessel_match_idx ON bronze.uscg_vessel (build_year, (regexp_replace(upper(vessel_name), '[^A-Z0-9]', '', 'g')));
CREATE INDEX uscg_vessel_on_idx    ON bronze.uscg_vessel (official_number);

COMMENT ON TABLE bronze.uscg_vessel IS 'USCG documented vessels, one monthly snapshot per load. Organization owners only; NEVER add person-name or address columns (standing rule).';
$FILE_TAG_27$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000019_uscg_vessels.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_28$
-- The Nala Project: migration 20 — merge a duplicate entity into the one BJ keeps (BJ Nov 26, 2026: "Yes, build it").
-- Use: the same boat listed by two brokers (BELLE at Hinckley and at Wellington).
-- Append-only (decision 25): nothing is edited or deleted. For the duplicate:
--   1. each current claim is COPIED onto the survivor (same value, source, dates, evidence), then the original is retired
--      ('superseded', reason 'merged into …'). An accepted claim stays accepted unless the survivor already has a
--      different accepted value for that fact: then the copy is 'proposed' for the curator to settle.
--      A copy is skipped when the survivor already holds the same value from the same source.
--   2. each current relationship (its listings, design, builder) is re-pointed the same way.
--   3. core.entity.merged_into is set (the change log records 'entities_merged').

CREATE FUNCTION core.merge_entity(p_dup uuid, p_into uuid, p_by text, p_reason text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  d core.entity; s core.entity; c core.claim; r core.relationship;
  why text; new_status text;
  n_claims int := 0; n_rels int := 0; n_skipped int := 0; n_to_review int := 0;
BEGIN
  SELECT * INTO d FROM core.entity WHERE entity_id = p_dup FOR UPDATE;
  SELECT * INTO s FROM core.entity WHERE entity_id = p_into FOR UPDATE;
  IF d.entity_id IS NULL OR s.entity_id IS NULL THEN RAISE EXCEPTION 'entity not found'; END IF;
  IF d.entity_id = s.entity_id THEN RAISE EXCEPTION 'cannot merge an entity into itself'; END IF;
  IF d.entity_type <> s.entity_type THEN RAISE EXCEPTION 'cannot merge a % into a %', d.entity_type, s.entity_type; END IF;
  IF d.merged_into IS NOT NULL OR s.merged_into IS NOT NULL THEN RAISE EXCEPTION 'one of them is already merged'; END IF;
  why := format('merged into %s (%s)%s', s.label, s.entity_id, COALESCE(': ' || p_reason, ''));

  -- 1. claims
  FOR c IN SELECT * FROM core.claim WHERE entity_id = p_dup AND recorded_to IS NULL
                                      AND status IN ('proposed','accepted','disputed') ORDER BY claim_id LOOP
    IF EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = p_into AND x.attribute = c.attribute AND x.value = c.value
                  AND x.source_id IS NOT DISTINCT FROM c.source_id AND x.recorded_to IS NULL AND x.status <> 'rejected') THEN
      n_skipped := n_skipped + 1;
    ELSE
      new_status := c.status;
      IF c.status = 'accepted' AND NOT c.multi_valued AND EXISTS (
           SELECT 1 FROM core.claim x WHERE x.entity_id = p_into AND x.attribute = c.attribute AND x.status = 'accepted'
              AND x.recorded_to IS NULL AND x.valid_period && c.valid_period) THEN
        new_status := 'proposed';          -- two accepted values disagree: the curator settles it
        n_to_review := n_to_review + 1;
      END IF;
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                              asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason,
                              accepted_at, note)
      VALUES (p_into, c.attribute, c.value, c.valid_period, c.source_id, c.locator, c.evidence_type, c.basis,
              c.asserted_by, c.asserted_kind, c.confidence, new_status,
              CASE WHEN new_status = 'accepted' THEN c.decided_by END,
              CASE WHEN new_status = 'accepted' THEN c.decided_at END,
              CASE WHEN new_status = 'accepted' THEN c.decision_reason END,
              CASE WHEN new_status = 'accepted' THEN c.accepted_at END,
              concat_ws('; ', c.note, format('moved from merged duplicate %s (claim %s)', d.label, c.claim_id)));
      n_claims := n_claims + 1;
    END IF;
    UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = p_by,
                          decided_at = clock_timestamp(), decision_reason = why
     WHERE claim_id = c.claim_id;
  END LOOP;

  -- 2. relationships, both directions
  FOR r IN SELECT * FROM core.relationship WHERE (from_entity = p_dup OR to_entity = p_dup) AND recorded_to IS NULL
                                             AND status IN ('proposed','accepted','disputed') ORDER BY rel_id LOOP
    IF NOT EXISTS (
         SELECT 1 FROM core.relationship x
          WHERE x.from_entity = CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END
            AND x.to_entity   = CASE WHEN r.to_entity   = p_dup THEN p_into ELSE r.to_entity END
            AND x.rel_type = r.rel_type AND x.recorded_to IS NULL AND x.status <> 'rejected')
       AND (CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END)
           <> (CASE WHEN r.to_entity = p_dup THEN p_into ELSE r.to_entity END) THEN
      INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator,
                                     asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, note)
      VALUES (CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END,
              CASE WHEN r.to_entity   = p_dup THEN p_into ELSE r.to_entity END,
              r.rel_type, r.role, r.valid_period, r.source_id, r.locator, r.asserted_by, r.asserted_kind, r.confidence,
              r.status, r.decided_by, r.decided_at, r.decision_reason,
              concat_ws('; ', r.note, format('moved from merged duplicate %s (rel %s)', d.label, r.rel_id)));
      n_rels := n_rels + 1;
    ELSE
      n_skipped := n_skipped + 1;
    END IF;
    UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = p_by,
                                 decided_at = clock_timestamp(), decision_reason = why
     WHERE rel_id = r.rel_id;
  END LOOP;

  -- 3. the duplicate now points at the survivor (logged as 'entities_merged')
  UPDATE core.entity SET merged_into = p_into, merged_at = clock_timestamp() WHERE entity_id = p_dup;

  RETURN jsonb_build_object('kept', s.label, 'merged', d.label, 'claims_moved', n_claims,
                            'relationships_moved', n_rels, 'already_there', n_skipped, 'to_review', n_to_review);
END $$;

COMMENT ON FUNCTION core.merge_entity IS 'Merge duplicate p_dup into p_into: copy current claims/relationships, retire the originals, set merged_into. Append-only (decision 25).';
$FILE_TAG_28$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000020_merge_entity.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_29$
-- The Nala Project: migration 21 — fleet register (decision 55, BJ Nov 26, 2026: "Load clear ones only").
-- Every USCG-documented boat that clearly fits one of our designs becomes a hull, listed for sale or not.
-- uscg_status records, month by month, whether the boat is still in the Coast Guard file (survival / scarcity counts).

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('uscg_status', '{hull}', 'text', NULL, false,
   'documented | not_in_uscg_file. Valid from the USCG snapshot month it was seen (fleet register, decision 55)')
ON CONFLICT (attribute) DO NOTHING;
$FILE_TAG_29$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000021_fleet_register.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_30$
-- The Nala Project: migration 22 — registries beyond the USCG, starting with Canada (decision 56, BJ Nov 26, 2026: "Yes, build it").
-- 1. ref.builder_mic: the 3-letter manufacturer code at the start of a HIN -> one of our builders. Learned from the
--    USCG file (which has HIN and builder name); BJ confirms each, like ref.name_alias. Only confirmed codes are used.
-- 2. bronze.registry_snapshot / bronze.registry_vessel: one table for every country's register (region-grouped).
--    Canada first (Transport Canada Large Vessels register, Open Government Licence - Canada). USCG moves in later.
-- 3. attribute 'registration': {registry, number} — a boat can hold several over its life (US, then Canada …).

INSERT INTO ref.site_policy VALUES
  ('https://open.canada.ca','Transport Canada: Canadian Register of Large Vessels (open data)','2026-11-26',
   'allowed (Crawl-delay 20)','no','https://open.canada.ca/en/open-government-licence-canada',
   'Open Government Licence - Canada: copy, adapt and use commercially with attribution. Files from opendatatc.tc.canada.ca. BJ OK''d the download Nov 26, 2026. No owner or builder columns in the file.',
   'GREEN_LICENSED','Confirmed by BJ 2026-11-26 (Claude read licence)')
ON CONFLICT (site) DO NOTHING;

CREATE TABLE ref.builder_mic (
    mic           text PRIMARY KEY CHECK (mic ~ '^[A-Z0-9]{3}$'),
    builder       text NOT NULL,              -- party label of the builder in core.entity, e.g. 'Hinckley'
    status        text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','confirmed','ambiguous')),
    seen          int,                        -- USCG boats with this code and this builder when proposed
    example       text,                       -- the USCG builder spelling seen most
    note          text,
    confirmed_by  text,
    confirmed_on  date
);

-- Proposals: each code seen on 2+ USCG boats whose builder text contains a confirmed spelling of one of our builders
INSERT INTO ref.builder_mic (mic, builder, seen, example, note)
SELECT DISTINCT ON (mic) mic, builder, n, example, 'learned from USCG ' || snap
  FROM (
    SELECT left(upper(regexp_replace(v.hin, '[^A-Za-z0-9]', '', 'g')), 3) AS mic,
           p.label AS builder, count(*) AS n, mode() WITHIN GROUP (ORDER BY v.builder) AS example, v.snapshot AS snap
      FROM bronze.uscg_vessel v
      JOIN core.entity p ON p.entity_type = 'party' AND p.merged_into IS NULL
       AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'hull_built_by'
                      AND r.recorded_to IS NULL AND r.status <> 'rejected')
      JOIN LATERAL (SELECT p.label AS s UNION SELECT a.alias FROM ref.name_alias a
                     WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)) sp ON true
     WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
       AND v.hin ~ '^[A-Za-z]{3}'
       AND length(regexp_replace(upper(sp.s), '[^A-Z0-9]', '', 'g')) >= 4
       AND regexp_replace(upper(coalesce(v.builder, '')), '[^A-Z0-9]', '', 'g')
           LIKE '%' || regexp_replace(upper(sp.s), '[^A-Z0-9]', '', 'g') || '%'
     GROUP BY 1, 2, 5
    HAVING count(*) >= 2
  ) x
 ORDER BY mic, n DESC;

CREATE TABLE bronze.registry_snapshot (
    registry    text NOT NULL,                -- 'CA-TC' (Transport Canada) …
    snapshot    text NOT NULL,                -- 'YYYY-MM' of the file
    region      text NOT NULL CHECK (region IN ('US','Canada','Caribbean/Mexico/Gulf','Europe','Other')),
    file_name   text NOT NULL,
    sha256      text NOT NULL,
    rows_read   int  NOT NULL,
    rows_kept   int  NOT NULL,
    source_id   bigint REFERENCES bronze.source(source_id),
    loaded_at   timestamptz NOT NULL DEFAULT now(),
    loaded_by   text NOT NULL DEFAULT current_user,
    PRIMARY KEY (registry, snapshot)
);

-- Vessel particulars only. No person-name or address columns, ever (standing rule).
CREATE TABLE bronze.registry_vessel (
    registry      text NOT NULL,
    snapshot      text NOT NULL,
    registry_id   text NOT NULL,              -- that country's official number
    vessel_name   text,
    hin           text,
    mic           text,                       -- first 3 letters of the HIN (builder code)
    hull_number   text,
    build_year    int,
    port          text,                       -- port of registry
    descriptor    text,                       -- 'PLEASURE CRAFT', …
    material      text,
    propulsion    text,                       -- Canada: 'AUXILIARY' = sail with engine, 'SAIL'
    length_ft     numeric,                    -- converted from metres where needed
    breadth_ft    numeric,
    gross_ton     numeric,
    PRIMARY KEY (registry, snapshot, registry_id),
    FOREIGN KEY (registry, snapshot) REFERENCES bronze.registry_snapshot (registry, snapshot)
);
CREATE INDEX registry_vessel_mic_idx ON bronze.registry_vessel (mic);
CREATE INDEX registry_vessel_hin_idx ON bronze.registry_vessel (hin);

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('registration', '{hull}', 'json', NULL, true,
   '{"registry": "CA-TC", "number": "801441"}: a national registration; several over a boat''s life (decision 56)')
ON CONFLICT (attribute) DO NOTHING;
$FILE_TAG_30$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000022_registries_canada.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_31$
-- The Nala Project: migration 23 — BJ confirms builder codes (HIN manufacturer codes) from migration 22 (Nov 26, 2026).
-- Confirmed: each seen on 3+ USCG boats with one clear builder. Left 'proposed': codes seen on only 2-4 boats.
-- CTY is Catalina's code (171 boats in Canada); it was linked to Morris by a dealer name ("BOB MORRIS YACHT SALES").

UPDATE ref.builder_mic SET status = 'ambiguous', note = 'CTY = Catalina (banned brand); dealer name "Bob Morris Yacht Sales" misled the match. Never use.'
 WHERE mic = 'CTY';

UPDATE ref.builder_mic SET status = 'confirmed', confirmed_by = 'BJ', confirmed_on = '2026-11-26'
 WHERE status = 'proposed'
   AND mic IN ('HRH','THC','TMY','LHB','MJE','NHN','SBC','HWS','PAI','TSQ','PAJ','PAS','XYG','ZKR');

DO $$ BEGIN
  -- codes are learned from the USCG load; on an empty database (production rebuild) the replay brings them instead
  IF EXISTS (SELECT 1 FROM ref.builder_mic) AND (SELECT count(*) FROM ref.builder_mic WHERE status = 'confirmed') <> 14 THEN
    RAISE EXCEPTION 'expected 14 confirmed builder codes';
  END IF;
END $$;
$FILE_TAG_31$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000023_confirm_builder_codes.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_32$
-- The Nala Project: migration 24 — design catalog from the registries (decision 57, BJ Nov 26, 2026: "Yes, build it").
-- Boats of one model cluster at one size. Each cluster (builder + registered length to the foot) is a candidate model.
-- BJ names it and marks it sail / power / skip in the console. A sail cluster becomes (or joins) a design, and its
-- registered size feeds the fleet registers. Same model name on two clusters = one design.

CREATE TABLE ref.design_cluster (
    cluster_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    builder           text NOT NULL,          -- builder party label, e.g. 'Sabre Yachts'
    length_ft         int  NOT NULL,          -- registered length, rounded to the foot (the cluster key)
    median_len        numeric,                -- registered length (median of the cluster)
    median_beam       numeric,
    year_from         int,
    year_to           int,
    boats             int  NOT NULL,
    examples          text,                   -- a few vessel names
    existing_designs  text,                   -- designs already on file that fit (hint for BJ)
    source            text,                   -- 'USCG 2026-11'
    status            text NOT NULL DEFAULT 'new' CHECK (status IN ('new','sail','power','skip')),
    model_name        text,                   -- BJ's name, e.g. 'Sabre 34'
    design_id         uuid REFERENCES core.entity(entity_id),
    decided_by        text,
    decided_at        timestamptz,
    UNIQUE (builder, length_ft)
);
COMMENT ON TABLE ref.design_cluster IS 'Candidate models from registry size clusters; BJ names and classifies them (decision 57).';

-- Business rule (BJ Nov 26, 2026): high-end power boats are out of scope ("stink pots"), however fine.
-- Brands are excluded wherever a builder name is seen; models are power lines of builders we track (BJ marks their
-- size groups Power in the design catalog; the scope gate already drops them from broker listings).
CREATE TABLE ref.power_exclusion (
    name      citext PRIMARY KEY,
    kind      text NOT NULL CHECK (kind IN ('brand','model')),
    note      text,
    added_on  date NOT NULL DEFAULT current_date,
    added_by  text NOT NULL DEFAULT 'BJ'
);
INSERT INTO ref.power_exclusion (name, kind, note, added_on) VALUES
  ('Hunt',           'brand', 'Hunt Yachts (power)', '2026-11-26'),
  ('Grand Banks',    'brand', 'trawlers / power', '2026-11-26'),
  ('Fleming',        'brand', 'Fleming Yachts (power)', '2026-11-26'),
  ('Palm Beach',     'brand', 'Palm Beach Motor Yachts (BJ said "palm coast"; confirm)', '2026-11-26'),
  ('Talaria',        'brand', 'Hinckley''s power line (The Talaria Company)', '2026-11-26'),
  ('Picnic Boat',    'model', 'Hinckley Picnic Boat (jet power)', '2026-11-26'),
  ('WhisperJet',     'model', 'Little Harbor WhisperJet (power)', '2026-11-26'),
  ('Salon Express',  'model', 'Sabre Salon Express (power)', '2026-11-26');
$FILE_TAG_32$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000024_design_catalog.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_33$
-- The Nala Project: migration 25 — split a catalog group by build year (BJ Nov 26, 2026).
-- One size group can hold two different boats by era (Hinckley 36 ft: sail before 1990, Picnic Boats after;
-- Sabre 38 ft: the sailboat in the 1980s, the Express in the 2010s). Each group now covers a year range; a split
-- turns one row into two, each named and decided on its own. Fleet registers only match boats inside the range.

ALTER TABLE ref.design_cluster
  ADD COLUMN year_min int NOT NULL DEFAULT 0,      -- first build year this group covers (0 = no lower bound)
  ADD COLUMN year_max int NOT NULL DEFAULT 9999;   -- last build year (9999 = no upper bound)

ALTER TABLE ref.design_cluster DROP CONSTRAINT design_cluster_builder_length_ft_key;
ALTER TABLE ref.design_cluster ADD CONSTRAINT design_cluster_era_key UNIQUE (builder, length_ft, year_min);
ALTER TABLE ref.design_cluster ADD CONSTRAINT design_cluster_era_check CHECK (year_min <= year_max);

-- Split group p_id at year p_year: the group keeps years before p_year; a new group gets p_year onward (status 'new').
-- Counts are refreshed by the next catalog build (console "Refresh catalog").
CREATE FUNCTION ref.split_design_cluster(p_id bigint, p_year int, p_by text) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE c ref.design_cluster; new_id bigint;
BEGIN
  SELECT * INTO c FROM ref.design_cluster WHERE cluster_id = p_id FOR UPDATE;
  IF c.cluster_id IS NULL THEN RAISE EXCEPTION 'catalog group % not found', p_id; END IF;
  IF p_year <= c.year_min OR p_year > c.year_max THEN
    RAISE EXCEPTION 'split year % must be inside the group''s years (% to %)', p_year, c.year_min, c.year_max;
  END IF;
  UPDATE ref.design_cluster SET year_max = p_year - 1 WHERE cluster_id = p_id;
  INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, source, status, decided_by, decided_at)
  VALUES (c.builder, c.length_ft, p_year, c.year_max, 0, 'split by ' || p_by || ' at ' || p_year, 'new', NULL, NULL)
  RETURNING cluster_id INTO new_id;
  RETURN new_id;
END $$;

-- Power-list exceptions (BJ Nov 26, 2026: "one exception to Nordhavn (there always is): they built a ~50 ft motorsailer").
-- except_when: comma-separated words; when a listing's make/model/name contains one, the exclusion does NOT apply.
-- Motorsailers are allowed by ADMISSION_STANDARD §7.3. The USCG file has no model names, so this works on broker
-- listings; a registered motorsailer is added by hand.
ALTER TABLE ref.power_exclusion ADD COLUMN except_when text;
INSERT INTO ref.power_exclusion (name, kind, note, except_when, added_on) VALUES
  ('Nordhavn', 'brand', 'trawlers (power; many built by Ta Shing). Exception: the Nordhavn motorsailer (~50-56 ft; Claude recalls the 56 MS, BJ to confirm)',
   'motorsailer,motor sailer,motor-sailer', '2026-11-26')
ON CONFLICT (name) DO NOTHING;
$FILE_TAG_33$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000025_catalog_year_split.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_34$
-- The Nala Project: migration 26 — images (BJ Nov 26, 2026: sail plan, line drawing, sailing shot, interior per model).
-- Only public-domain or properly licensed images, each with its licence, author and credit (never broker photos,
-- never watermark-stripped). Images show a SISTER SHIP of the model (or a designer's work), not a specific boat,
-- unless depicts = 'boat'. BJ approves each one (status) before it appears on a Pedigree Report.

CREATE TABLE bronze.image (
    image_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sha256        text NOT NULL UNIQUE,
    depicts       text NOT NULL CHECK (depicts IN ('sistership','designer_work','boat')),
    kind          text NOT NULL CHECK (kind IN ('photo','brochure','sail_plan','line_drawing','interior','portrait','logo')),
    subject       text NOT NULL,                       -- model or designer as named when collected, e.g. 'Hinckley Bermuda 40'
    design_id     uuid REFERENCES core.entity(entity_id),
    party_id      uuid REFERENCES core.entity(entity_id),
    source        text NOT NULL,                       -- 'Wikimedia Commons'
    title         text,
    page_url      text,                                -- the image's page at the source (licence proof)
    file_url      text,
    local_path    text NOT NULL,                       -- bronze_local/images/...
    mime          text,
    width         int,
    height        int,
    license       text NOT NULL,                       -- 'CC0', 'Public domain', 'CC BY 4.0', 'CC BY-SA 4.0'
    license_url   text,
    author        text,
    credit        text,                                -- the credit line to show
    status        text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','rejected')),
    decided_by    text,
    decided_at    timestamptz,
    loaded_at     timestamptz NOT NULL DEFAULT now(),
    CHECK (license ~* '^(public domain|pd|cc0|cc[- ]by)')
);
CREATE INDEX image_design_idx ON bronze.image (design_id);
COMMENT ON TABLE bronze.image IS 'Freely licensed images with credits; sister-ship by default; curator approves (BJ Nov 26, 2026).';
$FILE_TAG_34$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000026_images.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_35$
-- The Nala Project: migration 27 — Robert Perry and Valiant (BJ Nov 26, 2026: "throw in Robert Perry, he is a boss too;
-- that now includes the Valiants"; "add valiant and perry").
-- Perry -> Valiant 40 / 42 / 32 are BJ's call (accepted). Perry -> Baba 30 / 35 / 40 (built by Ta Shing) are Claude's
-- knowledge: PROPOSED for BJ to confirm. Uniflite built early Valiant 40 hulls but also power boats: not an alias.

-- 1. the people and the yard
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', x, 'curator:bj' FROM (VALUES ('Robert Perry'), ('Valiant Yachts')) v(x)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'party' AND e.label = v.x AND e.merged_into IS NULL);

-- 2. name spellings (confirmed: BJ named them)
INSERT INTO ref.name_alias (kind, alias, canonical, status, confirmed_by, confirmed_on, note) VALUES
  ('builder',  'Valiant Yachts',              '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('builder',  'Valiant',                     '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', 'short form'),
  ('builder',  'Valiant Yachts Corp',         '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('builder',  'Valiant Yacht Corporation',   '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Robert Perry',                '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Robert H. Perry',             '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Bob Perry',                   '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Perry Design Review',         '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', 'his design office')
ON CONFLICT (kind, alias) DO NOTHING;

-- 3. Valiant's HIN builder code (seen in the USCG and Canadian files)
INSERT INTO ref.builder_mic (mic, builder, status, seen, example, note, confirmed_by, confirmed_on) VALUES
  ('VAL', 'Valiant Yachts', 'confirmed', 1, 'VALIANT YACHTS', 'BJ added Valiant Nov 26; few HINs seen so far, watch it', 'BJ', '2026-11-26')
ON CONFLICT (mic) DO NOTHING;

-- 4. the models BJ named: built by Valiant, designed by Perry
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', x, 'curator:bj' FROM (VALUES ('Valiant 40'), ('Valiant 42'), ('Valiant 32')) v(x)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND lower(e.label) = lower(v.x) AND e.merged_into IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT d.entity_id, p.entity_id, 'built_by', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ Nov 26: Valiants'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Valiant 40','Valiant 42','Valiant 32') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Valiant Yachts' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = d.entity_id AND r.to_entity = p.entity_id AND r.rel_type = 'built_by' AND r.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ Nov 26: Perry designed the Valiants'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Valiant 40','Valiant 42','Valiant 32') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Robert Perry' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 5. Perry also drew the Babas (built by Ta Shing): proposed, for BJ to confirm
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, note)
SELECT p.entity_id, d.entity_id, 'designed', 'claude:knowledge', 'agent', 'single_source',
       'Robert Perry designed the Baba 30/35/40 for Ta Shing (to confirm)'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Baba 30','Baba 35','Baba 40') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Robert Perry' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 6. the Valiant 40 photos collected earlier now have their model
UPDATE bronze.image SET design_id = (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Valiant 40' AND merged_into IS NULL LIMIT 1)
 WHERE subject = 'Valiant 40' AND design_id IS NULL;
$FILE_TAG_35$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000027_perry_valiant.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_36$
-- The Nala Project: migration 28 — the 35 ft rule applies everywhere, not only to broker listings (BJ Nov 26, 2026:
-- "Sabre 28 sailboats are showing up ... excluded ... under 35 feet").
-- Rule (ADMISSION_STANDARD, admit.rs): LOA 35 ft or more, unless the builder is Morris, Shannon or Hinckley (Morris rule),
-- or the model is on BJ's exception list. Registry lengths can read a little under LOA: 0.5 ft tolerance (34.5 ft).
-- The $200K all-in rule is about one boat's price, so it applies to listings, not to models or registered boats.

CREATE TABLE ref.admission_exception (
    model     citext PRIMARY KEY,
    reason    text NOT NULL,
    added_by  text NOT NULL DEFAULT 'BJ',
    added_on  date NOT NULL DEFAULT current_date
);
INSERT INTO ref.admission_exception (model, reason, added_on) VALUES
  ('Sabre 34', 'BJ Nov 26: marginal, a loss leader; keep despite under 35 ft (and most under the $200K rule)', '2026-11-26');

CREATE FUNCTION ref.size_admitted(p_builder text, p_model text, p_length numeric) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT coalesce(p_length, 0) >= 34.5                                          -- 35 ft, with 0.5 ft registry tolerance
      OR coalesce(p_builder, '') ~* '(morris|shannon|hinckley)'                  -- the Morris rule
      OR EXISTS (SELECT 1 FROM ref.admission_exception e WHERE e.model = p_model) -- BJ's exceptions
$$;
COMMENT ON FUNCTION ref.size_admitted IS '35 ft rule (0.5 ft registry tolerance) + Morris rule + BJ exception list (migration 28)';

-- Apply it to the catalog: groups that fail are skipped (BJ's earlier Sail on them came from a bulk action without the rule)
UPDATE ref.design_cluster
   SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

-- ... and to their images
UPDATE bronze.image SET status = 'rejected', decided_by = 'rule:size', decided_at = now()
 WHERE status <> 'rejected'
   AND design_id IN (SELECT design_id FROM ref.design_cluster WHERE decided_by = 'rule:size' AND design_id IS NOT NULL)
   AND design_id NOT IN (SELECT design_id FROM ref.design_cluster WHERE status = 'sail' AND design_id IS NOT NULL);
$FILE_TAG_36$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261126000028_size_rule_everywhere.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_37$
-- The Nala Project: migration 29 — auto-review policy for initial loads (decision 60, BJ Nov 27, 2026:
-- "no human can reasonably verify 13k ... automate that with some standard criteria for the initial load").
-- Rules accept facts that meet a clear standard; only true exceptions are left for BJ. Every automatic decision goes
-- through core.decide_claim (same history as a click) and records decided_by = p_by and the rule in decision_reason.
--   R1 government record: registry facts (USCG, Transport Canada) on boats with at most one candidate model
--   R2 one model:         a boat's model + builder links when it has exactly one candidate model
--   R3 strong match:      USCG facts matched to a broker boat by name + year + builder (not the "VERIFY" ones)
-- Never automatic: two candidate models, "VERIFY" matches, a value that contradicts one BJ already accepted.

CREATE FUNCTION core.auto_review(p_by text DEFAULT 'rule:initial-load-v1')
RETURNS TABLE (rule text, accepted bigint) LANGUAGE plpgsql AS $$
DECLARE c record; r1 bigint := 0; r2 bigint := 0; r3 bigint := 0; held bigint := 0;
BEGIN
  -- boats with at most one candidate model (two or more = BJ picks)
  CREATE TEMP TABLE _one_model ON COMMIT DROP AS
  SELECT h.entity_id FROM core.entity h
   WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
     AND (SELECT count(*) FROM core.relationship r WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design'
                                                  AND r.recorded_to IS NULL AND r.status <> 'rejected') <= 1;

  -- R1 + R3: registry facts
  FOR c IN
    SELECT cl.claim_id, cl.entity_id, cl.attribute, cl.value, cl.valid_period, cl.multi_valued, cl.asserted_by
      FROM core.claim cl JOIN _one_model o ON o.entity_id = cl.entity_id
     WHERE cl.status = 'proposed' AND cl.recorded_to IS NULL AND cl.basis = 'registry'
       AND coalesce(cl.note, '') NOT LIKE '%VERIFY%'
     ORDER BY cl.claim_id
  LOOP
    -- a different value BJ (or a rule) already accepted for the same fact and dates: leave it for BJ
    IF NOT c.multi_valued AND EXISTS (
         SELECT 1 FROM core.claim x WHERE x.entity_id = c.entity_id AND x.attribute = c.attribute AND x.status = 'accepted'
            AND x.recorded_to IS NULL AND x.valid_period && c.valid_period AND x.value <> c.value) THEN
      held := held + 1;
      CONTINUE;
    END IF;
    PERFORM core.decide_claim(c.claim_id, 'accepted', p_by,
      CASE WHEN c.asserted_by = 'extractor:uscg-v1' THEN 'R3 strong registry match (name + year + builder)'
           ELSE 'R1 government record (registry)' END);
    IF c.asserted_by = 'extractor:uscg-v1' THEN r3 := r3 + 1; ELSE r1 := r1 + 1; END IF;
  END LOOP;

  -- R2: model + builder links of boats with exactly one candidate model
  UPDATE core.relationship r
     SET status = 'accepted', decided_by = p_by, decided_at = clock_timestamp(), decision_reason = 'R2 one candidate model'
   WHERE r.status = 'proposed' AND r.recorded_to IS NULL AND r.rel_type IN ('instance_of_design', 'hull_built_by')
     AND r.from_entity IN (SELECT entity_id FROM _one_model)
     AND r.asserted_by IN ('extractor:uscg-fleet-v1', 'extractor:canada-v1');
  GET DIAGNOSTICS r2 = ROW_COUNT;

  RETURN QUERY VALUES ('R1 government record', r1), ('R2 one candidate model', r2),
                      ('R3 strong registry match', r3), ('held: contradicts an accepted value', held);
END $$;

COMMENT ON FUNCTION core.auto_review IS 'Initial-load auto-review policy v1 (decision 60): R1 registry facts, R2 single-model links, R3 strong USCG matches; exceptions left for the curator.';
$FILE_TAG_37$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000029_auto_review.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_38$
-- The Nala Project: migration 30 — design families (decision 61, BJ Nov 27, 2026).
-- "In this echelon a design class is a family: a B-40 can be rigged yawl, sloop or cutter; a Little Harbor 58
--  (Lamlash) was built to 59 ft." The 2 ft rule is "valid in almost all cases": same builder, nominal sizes within
-- 2 ft, overlapping years = ONE model. Rig and actual LOA are facts about the boat, not the design.
-- Exceptions are pairs BJ names as truly different designs, told apart by build year.

CREATE TABLE ref.distinct_designs (
    older_design  text NOT NULL,     -- the design built before split_year
    newer_design  text NOT NULL,     -- the design built from split_year on
    split_year    int  NOT NULL,
    note          text,
    added_by      text NOT NULL DEFAULT 'BJ',
    added_on      date NOT NULL DEFAULT current_date,
    PRIMARY KEY (older_design, newer_design)
);
INSERT INTO ref.distinct_designs (older_design, newer_design, split_year, note, added_on) VALUES
  ('Morris 36', 'Morris M36', 2000, 'BJ: the Morris 36 is a lovely cruising model; the M36 is the S&S "glass slipper" day sailor (from 2004)', '2026-11-27'),
  ('Sabre 36',  'Sabre 363',  1990, 'BJ: the older Sabre 36 and the newer Jim Taylor 363 are different designs', '2026-11-27'),
  ('Sabre 42',  'Sabre 402',  1995, 'BJ: the Sabre 42 is the older model, the Sabre 402 the more recent one', '2026-11-27');

-- R4, run before R1-R3: settle boats with more than one candidate model
CREATE FUNCTION core.settle_models(p_by text) RETURNS TABLE (step text, n bigint) LANGUAGE plpgsql AS $$
DECLARE p record; merged bigint := 0; dups bigint := 0; by_year bigint := 0;
BEGIN
  -- 1. family merge: ONE pass, every pair judged on the catalog groups as they are before any merge, so a merge
  --    can never widen a model's years and pull in a third model (no chains)
  CREATE TEMP TABLE _fam ON COMMIT DROP AS
    SELECT dc.design_id, dc.builder, avg(dc.median_len) AS len, min(dc.year_from) AS y1, max(dc.year_to) AS y2, sum(dc.boats) AS boats
      FROM ref.design_cluster dc JOIN core.entity e ON e.entity_id = dc.design_id AND e.merged_into IS NULL
     WHERE dc.status = 'sail' GROUP BY 1, 2;
  FOR p IN
      WITH cand AS (       -- the model pairs boats are torn between
        SELECT DISTINCT least(r1.to_entity::text, r2.to_entity::text)::uuid AS a, greatest(r1.to_entity::text, r2.to_entity::text)::uuid AS b
          FROM core.relationship r1 JOIN core.relationship r2 ON r2.from_entity = r1.from_entity AND r2.to_entity <> r1.to_entity
         WHERE r1.rel_type = 'instance_of_design' AND r2.rel_type = 'instance_of_design'
           AND r1.recorded_to IS NULL AND r2.recorded_to IS NULL AND r1.status <> 'rejected' AND r2.status <> 'rejected')
      SELECT CASE WHEN fa.boats >= fb.boats THEN c.b ELSE c.a END AS dup,
             CASE WHEN fa.boats >= fb.boats THEN c.a ELSE c.b END AS keep
        FROM cand c JOIN _fam fa ON fa.design_id = c.a JOIN _fam fb ON fb.design_id = c.b
        JOIN core.entity ea ON ea.entity_id = c.a JOIN core.entity eb ON eb.entity_id = c.b
       WHERE fa.builder = fb.builder AND abs(fa.len - fb.len) <= 2.0
         AND fa.y1 <= fb.y2 AND fb.y1 <= fa.y2                                     -- years overlap
         AND NOT EXISTS (SELECT 1 FROM ref.distinct_designs x
                          WHERE (x.older_design, x.newer_design) IN ((ea.label, eb.label), (eb.label, ea.label)))
    LOOP
      IF (SELECT merged_into FROM core.entity WHERE entity_id = p.dup) IS NULL
         AND (SELECT merged_into FROM core.entity WHERE entity_id = p.keep) IS NULL THEN
        PERFORM core.merge_entity(p.dup, p.keep, p_by, 'R4 design family: same builder, within 2 ft, overlapping years');
        UPDATE ref.design_cluster SET design_id = p.keep WHERE design_id = p.dup;
        merged := merged + 1;
      END IF;
  END LOOP;

  -- 2. the same model linked twice: keep the oldest link, reject the extras
  WITH extra AS (
    SELECT rel_id FROM (
      SELECT rel_id, row_number() OVER (PARTITION BY from_entity, to_entity ORDER BY rel_id) AS k
        FROM core.relationship WHERE rel_type = 'instance_of_design' AND recorded_to IS NULL AND status <> 'rejected') z
     WHERE k > 1)
  UPDATE core.relationship r SET status = 'rejected', decided_by = p_by, decided_at = clock_timestamp(),
         decision_reason = 'R4 duplicate link to the same model'
    FROM extra WHERE r.rel_id = extra.rel_id;
  GET DIAGNOSTICS dups = ROW_COUNT;

  -- 3. BJ's distinct pairs: keep the model that matches the boat's build year, reject the other
  WITH pick AS (
    SELECT r.rel_id
      FROM core.relationship r
      JOIN core.entity d ON d.entity_id = r.to_entity
      JOIN ref.distinct_designs x ON d.label IN (x.older_design, x.newer_design)
      JOIN LATERAL (SELECT c.value_num::int AS y FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                      AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1) yb ON true
     WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
       AND EXISTS (SELECT 1 FROM core.relationship r2 JOIN core.entity d2 ON d2.entity_id = r2.to_entity
                    WHERE r2.from_entity = r.from_entity AND r2.rel_type = 'instance_of_design' AND r2.recorded_to IS NULL
                      AND r2.status <> 'rejected' AND r2.rel_id <> r.rel_id AND d2.label IN (x.older_design, x.newer_design))
       AND d.label <> CASE WHEN yb.y < x.split_year THEN x.older_design ELSE x.newer_design END)
  UPDATE core.relationship r SET status = 'rejected', decided_by = p_by, decided_at = clock_timestamp(),
         decision_reason = 'R4 distinct designs: build year picks the other model'
    FROM pick WHERE r.rel_id = pick.rel_id;
  GET DIAGNOSTICS by_year = ROW_COUNT;

  RETURN QUERY VALUES ('R4 models merged as one family', merged), ('R4 duplicate links removed', dups),
                      ('R4 distinct pair settled by year', by_year);
END $$;

-- auto_review now settles models first (R4), then R1-R3
ALTER FUNCTION core.auto_review(text) RENAME TO auto_review_r1_r3;
CREATE FUNCTION core.auto_review(p_by text DEFAULT 'rule:initial-load-v1')
RETURNS TABLE (rule text, accepted bigint) LANGUAGE sql AS $$
  SELECT * FROM core.settle_models(p_by)
  UNION ALL
  SELECT * FROM core.auto_review_r1_r3(p_by)
$$;

-- BJ Nov 27: "keep SW51s/52s in the same class: absolutely none are the same boat in one way or another"
-- (Airborne in England: an SW51 with a carbon rig and 12 ft draft; Courageous in Marblehead: an old-school 51).
-- Differences live on the boat (rig, draft, refit); the class is one design. Merge the 52 into the 51.
DO $$ DECLARE a uuid; b uuid; BEGIN
  SELECT entity_id INTO a FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Sou''wester 52' AND merged_into IS NULL;
  SELECT entity_id INTO b FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Sou''wester 51' AND merged_into IS NULL;
  IF a IS NOT NULL AND b IS NOT NULL THEN
    PERFORM core.merge_entity(a, b, 'curator:bj', 'BJ: SW51 and SW52 are one class; differences are per boat');
    UPDATE ref.design_cluster SET design_id = b WHERE design_id = a;
  END IF;
END $$;
$FILE_TAG_38$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000030_design_family_rule.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_39$
-- The Nala Project: migration 31 — undo an accidental "Select all → Power" (Nov 26 21:00 UTC: all 141 catalog groups;
-- BJ: "my mistake"), keep the 35 ft rule as it was (BJ: "the Baba 35 is a sailboat"; Ta Shings under 35 ft stay out),
-- mark boats of excluded models "not admitted", and keep a history of catalog decisions from now on.

-- 1. history: every catalog decision is logged (so a mistake can be undone exactly next time)
CREATE FUNCTION ref.log_design_cluster() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status OR NEW.model_name IS DISTINCT FROM OLD.model_name OR NEW.design_id IS DISTINCT FROM OLD.design_id THEN
    INSERT INTO core.change_log (event_type, actor, payload)
    VALUES ('catalog_decided', coalesce(NEW.decided_by, current_user),
            jsonb_build_object('cluster_id', NEW.cluster_id, 'builder', NEW.builder, 'length_ft', NEW.length_ft, 'year_min', NEW.year_min,
                               'from', OLD.status, 'to', NEW.status, 'model_from', OLD.model_name, 'model_to', NEW.model_name));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER design_cluster_log AFTER UPDATE ON ref.design_cluster FOR EACH ROW EXECUTE FUNCTION ref.log_design_cluster();

-- 2. restore: every group switched at 21:00 goes back to Sail, except the groups marked Power on purpose earlier
UPDATE ref.design_cluster dc
   SET status = CASE WHEN (dc.builder, dc.length_ft, dc.year_min) IN (
                            ('Hinckley', 36, 1990),        -- Picnic Boats
                            ('Sabre Yachts', 38, 2000),    -- Sabre 38 Express
                            ('Sabre Yachts', 45, 0), ('Sabre Yachts', 47, 0), ('Sabre Yachts', 48, 0), ('Sabre Yachts', 53, 0), -- Salon Express line
                            ('Little Harbor', 34, 0),      -- WhisperJet
                            ('Ta Shing', 35, 1995), ('Ta Shing', 45, 1990), ('Ta Shing', 57, 0))  -- Nordhavn sizes
                     THEN 'power' ELSE 'sail' END,
       decided_by = 'restore:accidental-select-all', decided_at = now()
 WHERE dc.status = 'power' AND dc.decided_at >= '2026-11-26 21:00:00+00' AND dc.decided_at < '2026-11-26 21:01:00+00';

-- 3. the 35 ft rule (unchanged: 0.5 ft registry tolerance, Morris rule, exception list) applied to every group that isn't Power
UPDATE ref.design_cluster SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

-- 4. boats whose model has catalog groups but none Sail (excluded by BJ or the size rule): "not admitted".
--    Facts stay; the boats leave the lists, the fleet and the reports. (Applies again whenever a model is excluded.)
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT DISTINCT h.entity_id, 'admission_status', to_jsonb('rejected'::text), 'curator_observed', 'rule:catalog-excluded', 'system',
       'curator_observed', 'accepted', 'rule:catalog-excluded', now(), 'its model is excluded in the catalog (power / under 35 ft)', now(),
       'model: ' || d.label
  FROM core.entity h
  JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND h.created_by IN ('extractor:uscg-fleet-v1', 'extractor:canada-v1')
   AND EXISTS (SELECT 1 FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id)
   AND NOT EXISTS (SELECT 1 FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status = 'sail')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'admission_status' AND x.recorded_to IS NULL);
$FILE_TAG_39$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000031_catalog_restore_strict_size.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_40$
-- The Nala Project: migration 32 — BJ Nov 27, 2026: "Sabre 34 is a one-off exception ... skip it for now, disregard all Sabre 34s".
-- Off the exception list; its catalog group skipped by the 35 ft rule; every Sabre 34 boat marked "not admitted"
-- (facts kept, so they can come back later in one step).
DELETE FROM ref.admission_exception WHERE model = 'Sabre 34';

UPDATE ref.design_cluster SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT DISTINCT h.entity_id, 'admission_status', to_jsonb('rejected'::text), 'curator_observed', 'curator:bj', 'curator',
       'curator_observed', 'accepted', 'curator:bj', now(), 'BJ: disregard all Sabre 34s for now', now(), 'model: Sabre 34'
  FROM core.entity h
  JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Sabre 34'
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'admission_status' AND x.recorded_to IS NULL);
$FILE_TAG_40$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000032_drop_sabre_34.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_41$
-- The Nala Project: migration 33 — dossier blocks N1, N2, N5, N8 (DOSSIER_SPEC v0.2; decisions 66-67; BJ Nov 27, 2026).
-- Views read only curated facts (proposed facts are not shown in dossiers); nothing here writes boat data.

-- N1 Production: known hulls per model (hulls on file, not the builder's full production count)
CREATE VIEW gold.design_production AS
WITH h AS (
  SELECT r.to_entity AS design_id, r.from_entity AS hull_id,
         (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
            AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1) AS year_built,
         (SELECT c.value_text FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'hull_no'
            AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1) AS hull_no
    FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
   WHERE r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL
     AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                        AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL))
SELECT d.entity_id AS design_id, d.label AS design, count(*) AS hulls_on_file,
       min(h.year_built) AS first_year, max(h.year_built) AS last_year,
       (SELECT jsonb_object_agg(dec, n) FROM (SELECT coalesce((h2.year_built / 10 * 10)::text || 's', 'unknown') AS dec, count(*) AS n
                                                FROM h h2 WHERE h2.design_id = d.entity_id GROUP BY 1) z) AS by_decade,
       array_remove(array_agg(DISTINCT h.hull_no), NULL) AS hull_numbers
  FROM h JOIN core.entity d ON d.entity_id = h.design_id AND d.merged_into IS NULL
 GROUP BY d.entity_id, d.label;

-- N2 Survival (decision 66): silence never means lost
CREATE VIEW gold.hull_survival AS
WITH ev AS (   -- dated evidence that the boat exists: USCG "documented", registrations, listings, storage
  SELECT c.entity_id AS hull_id, lower(c.valid_period) AS seen_on, 'registry' AS kind
    FROM core.claim c WHERE c.attribute IN ('uscg_status', 'registration') AND c.status = 'accepted' AND c.recorded_to IS NULL
     AND (c.attribute <> 'uscg_status' OR c.value_text = 'documented') AND lower(c.valid_period) IS NOT NULL
  UNION ALL
  SELECT r.to_entity, lower(c.valid_period), 'listing'
    FROM core.relationship r JOIN core.claim c ON c.entity_id = r.from_entity AND c.attribute IN ('ask_price', 'listing_status')
                                                AND c.recorded_to IS NULL AND c.status <> 'rejected'
   WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected' AND lower(c.valid_period) IS NOT NULL
  UNION ALL
  SELECT r.from_entity, lower(r.valid_period), 'stored'
    FROM core.relationship r WHERE r.rel_type = 'stored_at' AND r.recorded_to IS NULL AND r.status = 'accepted'),
last AS (SELECT hull_id, max(seen_on) AS last_seen,
                (array_agg(kind ORDER BY seen_on DESC))[1] AS last_kind FROM ev GROUP BY hull_id)
SELECT h.entity_id AS hull_id, h.label,
       l.last_seen,
       CASE WHEN EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'lost_on'
                           AND x.status = 'accepted' AND x.recorded_to IS NULL) THEN 'Lost'
            WHEN l.last_seen IS NULL THEN 'Unknown'
            WHEN l.last_kind = 'stored' THEN 'Stored'
            WHEN l.last_seen >= (current_date - interval '10 years') THEN 'Active'
            ELSE 'Dormant' END AS survival,
       CASE WHEN l.last_seen IS NOT NULL AND l.last_seen < (current_date - interval '10 years')
            THEN 'last heard from ' || extract(year FROM l.last_seen)::int END AS note
  FROM core.entity h LEFT JOIN last l ON l.hull_id = h.entity_id
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL;

-- "Lost" needs a documented total loss: a dated fact with its source (an incident report), never silence
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('lost_on', '{hull}', 'date', NULL, false, 'Documented total loss (sinking, wreck, fire): needs a cited source. Silence is never loss (decision 66)'),
  ('gear', '{hull}', 'json', NULL, true, '{"maker", "category", "model", "mention"}: equipment named in a listing or record (N8)')
ON CONFLICT (attribute) DO NOTHING;

-- N5 Prices: CPI-U annual averages (US BLS, public domain) to show any year's price in today's dollars
CREATE TABLE ref.cpi (
    year     int PRIMARY KEY,
    cpi_u    numeric NOT NULL,          -- CPI-U, US city average, all items, annual average (1982-84 = 100)
    source   text NOT NULL DEFAULT 'US BLS series CUUR0000SA0'
);

CREATE VIEW gold.price_point AS
SELECT r.to_entity AS hull_id, r.from_entity AS listing_id,
       lower(c.valid_period) AS seen_on, extract(year FROM lower(c.valid_period))::int AS year,
       (c.value ->> 'amount')::numeric AS amount, c.value ->> 'currency' AS currency,
       CASE WHEN EXISTS (SELECT 1 FROM core.claim s WHERE s.entity_id = r.from_entity AND s.attribute = 'listing_status'
                           AND s.value_text = 'sold' AND s.recorded_to IS NULL AND s.status <> 'rejected') THEN 'ask (sold since)'
            ELSE 'ask' END AS price_kind,
       c.source_id, c.status
  FROM core.relationship r
  JOIN core.claim c ON c.entity_id = r.from_entity AND c.attribute = 'ask_price' AND c.recorded_to IS NULL AND c.status <> 'rejected'
 WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected' AND c.value ? 'amount';

-- the must-have trend by decade (decision 67): nominal and in today's dollars, with how many prices are behind it
CREATE VIEW gold.design_price_trend AS
SELECT d.entity_id AS design_id, d.label AS design, (p.year / 10 * 10) AS decade, count(*) AS price_points,
       round(percentile_cont(.5) WITHIN GROUP (ORDER BY p.amount)::numeric, 0) AS median_ask_nominal,
       round(percentile_cont(.5) WITHIN GROUP (ORDER BY p.amount * (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1)
                                                         / nullif(cpi.cpi_u, 0))::numeric, 0) AS median_ask_today_usd
  FROM gold.price_point p
  JOIN core.relationship r ON r.from_entity = p.hull_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.merged_into IS NULL
  LEFT JOIN ref.cpi cpi ON cpi.year = p.year
 WHERE p.currency = 'USD'
 GROUP BY d.entity_id, d.label, p.year / 10 * 10;

-- N8 Equipment makers (BJ: "yes agreed"); premium flag is BJ's call (left NULL)
CREATE TABLE ref.equipment_maker (
    maker     text PRIMARY KEY,
    category  text NOT NULL CHECK (category IN ('electronics','deck hardware','winches','spars','rigging','furlers','engines',
                                                 'sails','steering','autopilots','anchoring','water','electrical','other')),
    aliases   text[] NOT NULL DEFAULT '{}',
    premium   boolean,
    note      text
);
INSERT INTO ref.equipment_maker (maker, category, aliases, note) VALUES
  ('Raymarine','electronics','{Raytheon,Autohelm}','Raytheon/Autohelm became Raymarine'),
  ('B&G','electronics','{"Brookes & Gatehouse"}',NULL), ('Garmin','electronics','{}',NULL), ('Furuno','electronics','{}',NULL),
  ('Simrad','electronics','{}',NULL), ('Standard Horizon','electronics','{}',NULL), ('Icom','electronics','{}',NULL),
  ('Lewmar','winches','{}',NULL), ('Harken','deck hardware','{}',NULL), ('Andersen','winches','{}',NULL),
  ('Barient','winches','{}','older winches'), ('Barlow','winches','{}','older winches'), ('Antal','deck hardware','{}',NULL),
  ('Schaefer','deck hardware','{}',NULL), ('Spinlock','deck hardware','{}',NULL), ('Ronstan','deck hardware','{}',NULL),
  ('Seldén','spars','{Selden}',NULL), ('Hall Spars','spars','{"Hall Spars & Rigging"}',NULL), ('Kenyon','spars','{}',NULL),
  ('Isomat','spars','{}',NULL), ('Navtec','rigging','{}',NULL), ('Hayn','rigging','{}',NULL),
  ('Furlex','furlers','{}',NULL), ('Profurl','furlers','{}',NULL), ('Harken furler','furlers','{}',NULL),
  ('Leisure Furl','furlers','{}','in-boom'), ('Schaefer furler','furlers','{}',NULL),
  ('Yanmar','engines','{}',NULL), ('Westerbeke','engines','{}',NULL), ('Perkins','engines','{}',NULL),
  ('Volvo Penta','engines','{Volvo}',NULL), ('Beta Marine','engines','{Beta}',NULL), ('Universal','engines','{}',NULL),
  ('North Sails','sails','{}',NULL), ('Doyle','sails','{"Doyle Sails"}',NULL), ('Hood Sails','sails','{}',NULL),
  ('Quantum','sails','{"Quantum Sails"}',NULL), ('Elvström','sails','{Elvstrom}',NULL), ('UK Sailmakers','sails','{UK-Halsey}',NULL),
  ('Edson','steering','{}',NULL), ('Whitlock','steering','{}',NULL), ('Monitor','steering','{"Monitor windvane"}','windvane'),
  ('Max-Prop','other','{"Max Prop",MaxProp}','feathering propeller'), ('Spectra','water','{"Spectra Watermakers"}',NULL),
  ('Victron','electrical','{}',NULL), ('Mastervolt','electrical','{}',NULL), ('Lofrans','anchoring','{}',NULL),
  ('Maxwell','anchoring','{}',NULL), ('Rocna','anchoring','{}',NULL);
$FILE_TAG_41$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000033_dossier_n1_n2_n5_n8.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_42$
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
$FILE_TAG_42$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000034_membership.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_43$
-- The Nala Project: migration 35 — CPI-U annual averages 1950-2026 (US BLS, public domain; api.bls.gov, fetched Nov 27, 2026).
-- Lets gold.design_price_trend show prices in today's dollars (N5, decision 67). Source file: data/reference/cpi_u_annual.csv.
-- 2025 lacks October (BLS gap); 2026 is Jan-Oct, so "today's dollars" = 2026 dollars.
INSERT INTO ref.cpi (year, cpi_u, source) VALUES
  (1950, 24.067, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1951, 25.958, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1952, 26.55, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1953, 26.767, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1954, 26.85, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1955, 26.775, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1956, 27.183, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1957, 28.092, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1958, 28.858, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1959, 29.15, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1960, 29.575, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1961, 29.892, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1962, 30.25, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1963, 30.625, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1964, 31.017, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1965, 31.508, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1966, 32.458, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1967, 33.358, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1968, 34.783, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1969, 36.683, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1970, 38.825, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1971, 40.492, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1972, 41.817, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1973, 44.4, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1974, 49.308, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1975, 53.817, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1976, 56.908, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1977, 60.608, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1978, 65.233, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1979, 72.575, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1980, 82.408, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1981, 90.925, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1982, 96.5, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1983, 99.6, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1984, 103.883, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1985, 107.567, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1986, 109.608, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1987, 113.625, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1988, 118.258, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1989, 123.967, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1990, 130.658, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1991, 136.192, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1992, 140.317, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1993, 144.458, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1994, 148.225, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1995, 152.383, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1996, 156.85, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1997, 160.517, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1998, 163.008, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (1999, 166.575, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2000, 172.2, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2001, 177.067, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2002, 179.875, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2003, 183.958, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2004, 188.883, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2005, 195.292, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2006, 201.592, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2007, 207.342, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2008, 215.303, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2009, 214.537, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2010, 218.055, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2011, 224.939, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2012, 229.594, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2013, 232.957, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2014, 236.736, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2015, 237.017, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2016, 240.007, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2017, 245.12, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2018, 251.107, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2019, 255.657, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2020, 258.811, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2021, 270.97, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2022, 292.655, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2023, 304.702, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2024, 313.689, 'US BLS CUUR0000SA0, annual mean of 12 months'),
  (2025, 321.943, 'US BLS CUUR0000SA0, annual mean of 11 months'),
  (2026, 332.769, 'US BLS CUUR0000SA0, annual mean of 10 months')
ON CONFLICT (year) DO UPDATE SET cpi_u = EXCLUDED.cpi_u, source = EXCLUDED.source;
$FILE_TAG_43$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000035_cpi_u.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_44$
-- The Nala Project: migration 36 — the Bermuda 40's designer, with a cited source (BJ Nov 27, 2026: "it is bill tripp junior", "go with that").
-- Listings say only "Bill Tripp", which is ambiguous (Bill Tripp Jr. and his son Bill Tripp III both designed yachts), so the
-- loader never linked it (decision 47: never guess). The 1959 Bermuda 40 is Jr.'s: Lloyd's Register of Yachts 1980 lists the
-- Bermuda 40 OLINA II (1969, Henry R. Hinckley & Co., Southwest Harbor) with designer "William H. Tripp, Jr."
-- Facts only from the scan (archive.org, CC BY-NC-SA); no owner names taken.

-- 1. the source
INSERT INTO bronze.source (kind, tag, url, title, publisher, published_on, blob_path, policy_verdict, rights_note)
SELECT 'archive', 'LRY-1980', 'https://archive.org/details/lloyds-register-of-yachts-1980', 'Lloyd''s Register of Yachts 1980',
       'Lloyd''s Register', '1980-01-01', 'bronze_local/lry/LRY-1980_djvu.txt', 'GREEN_LICENSED', 'facts only (CC BY-NC-SA scan)'
WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'LRY-1980' AND url = 'https://archive.org/details/lloyds-register-of-yachts-1980');

-- 2. the designer as a party (naval architect)
INSERT INTO core.entity (entity_type, label)
SELECT 'party', 'Bill Tripp Jr.'
WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Bill Tripp Jr.' AND merged_into IS NULL);

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT p.entity_id, a.attr, to_jsonb(a.val), s.source_id, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'LRY 1980 lists designer William H. Tripp, Jr.', now(), a.note
  FROM core.entity p
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'LRY-1980' ORDER BY source_id LIMIT 1) s
  CROSS JOIN (VALUES ('party_name', 'Bill Tripp Jr.', 'full name William H. Tripp Jr.'),
                     ('party_role', 'naval_architect', NULL)) AS a(attr, val, note)
 WHERE p.entity_type = 'party' AND p.label = 'Bill Tripp Jr.' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- 3. "designed" links to the Bermuda 40 and its marks (curator-verified)
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, status)
SELECT p.entity_id, d.entity_id, 'designed', s.source_id, 'curator:bj', 'curator', 'accepted'
  FROM core.entity p
  JOIN core.entity d ON d.entity_type = 'design' AND d.merged_into IS NULL
                    AND d.label IN ('Hinckley Bermuda 40', 'Hinckley Bermuda 40 MKII', 'Hinckley Bermuda 40 MKIII')
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'LRY-1980' ORDER BY source_id LIMIT 1) s
 WHERE p.entity_type = 'party' AND p.label = 'Bill Tripp Jr.' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id
                     AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 4. the full name as written in Lloyd's, for future matching (the bare "Bill Tripp" stays ambiguous)
INSERT INTO ref.name_alias (kind, alias, canonical, status, confirmed_by, confirmed_on, note)
SELECT 'designer', 'William H. Tripp, Jr.', '{"Bill Tripp Jr."}', 'confirmed', 'BJ', current_date, 'BJ Nov 27: "it is bill tripp junior"'
WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias WHERE kind = 'designer' AND alias = 'William H. Tripp, Jr.');
$FILE_TAG_44$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000036_bermuda40_designer.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_45$
-- The Nala Project: migration 37 — the Block Island 40, the Bermuda 40's forerunner (BJ Nov 27, 2026: "reference the block island 40 too").
-- Source: Wikipedia "Block Island 40" (CC BY-SA; facts only, cited): designed by William Tripp, Jr. 1956-57, first built 1957
-- (Mark I American Boatbuilding / Beetle Boat; Mark II Metalmast Marine 1974-77; Mark III Migrator Yachts 1985-2000+); also sold
-- as the Vitesse 40; "modified by Tripp for Hinckley Yachts and sold as the Bermuda 40". The original commissioning owner is a
-- private person: not stored.

INSERT INTO bronze.source (kind, tag, url, title, publisher, fetched_at, policy_verdict, rights_note)
SELECT 'press', 'WP-BI40', 'https://en.wikipedia.org/wiki/Block_Island_40', 'Block Island 40 (Wikipedia)', 'Wikipedia', now(),
       'GREEN_LICENSED', 'facts only, cite (CC BY-SA)'
WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'WP-BI40');

INSERT INTO core.entity (entity_type, label)
SELECT 'design', 'Block Island 40'
WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Block Island 40' AND merged_into IS NULL);

-- design facts, curator-verified from the cited article
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, a.attr, to_jsonb(a.val), s.source_id, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'Wikipedia Block Island 40', now(), a.note
  FROM core.entity d
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'WP-BI40' ORDER BY source_id LIMIT 1) s
  CROSS JOIN (VALUES ('design_name', 'Block Island 40', 'also sold as the Vitesse 40; designed 1956-57, first built 1957; Mark I American Boatbuilding (Beetle Boat), Mark II Metalmast Marine 1974-77, Mark III Migrator Yachts 1985-2000+')) AS a(attr, val, note)
 WHERE d.entity_type = 'design' AND d.label = 'Block Island 40' AND d.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- Bill Tripp Jr. designed it; the Bermuda 40 (and its marks) derived from it
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, status)
SELECT f.entity_id, t.entity_id, x.rel, s.source_id, 'curator:bj', 'curator', 'accepted'
  FROM (VALUES ('party', 'Bill Tripp Jr.', 'design', 'Block Island 40', 'designed'),
               ('design', 'Hinckley Bermuda 40', 'design', 'Block Island 40', 'derived_from'),
               ('design', 'Hinckley Bermuda 40 MKII', 'design', 'Block Island 40', 'derived_from'),
               ('design', 'Hinckley Bermuda 40 MKIII', 'design', 'Block Island 40', 'derived_from')) AS x(ft, fl, tt, tl, rel)
  JOIN core.entity f ON f.entity_type = x.ft AND f.label = x.fl AND f.merged_into IS NULL
  JOIN core.entity t ON t.entity_type = x.tt AND t.label = x.tl AND t.merged_into IS NULL
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'WP-BI40' ORDER BY source_id LIMIT 1) s
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = f.entity_id AND r.to_entity = t.entity_id
                     AND r.rel_type = x.rel AND r.recorded_to IS NULL);
$FILE_TAG_45$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000037_block_island_40.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_46$
-- The Nala Project: migration 38 — curation replay (decision 71: production starts empty; BJ chose "Replay file").
-- core.replay_curation(file) re-applies dev's decisions to a freshly loaded database. Everything is matched by natural keys
-- (entity type + label, attribute + value, source url + content hash), never database ids. Safe to run again: anything already
-- decided the same way is skipped. Whatever it cannot place is counted and sampled in the result, never guessed.
-- Order: rule tables -> merges -> catalog -> facts -> links.

-- The live record behind a label: the unmerged one, or the one it was merged into (follows merge chains)
CREATE FUNCTION core.live_entity(p_type text, p_label text) RETURNS uuid LANGUAGE sql STABLE AS $f$
  WITH RECURSIVE m AS (
    SELECT entity_id, merged_into, 0 AS hop FROM core.entity WHERE entity_type = p_type AND label = p_label
    UNION ALL
    SELECT e.entity_id, e.merged_into, m.hop + 1 FROM core.entity e JOIN m ON e.entity_id = m.merged_into WHERE m.hop < 10)
  SELECT entity_id FROM m WHERE merged_into IS NULL ORDER BY hop LIMIT 1
$f$;

CREATE FUNCTION core.replay_curation(p jsonb, p_by text DEFAULT 'replay:dev') RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  r record; eid uuid; kid uuid; cid bigint; cur text; did uuid; fid uuid; tid uuid; sid bigint; rid bigint;
  out jsonb := '{}'; n_ok int; n_same int; n_miss int; miss jsonb;
BEGIN
  -- 1. rule tables: production gets exactly dev's lists (names, power list, builder codes, exceptions, distinct designs)
  DELETE FROM ref.name_alias;          INSERT INTO ref.name_alias          SELECT * FROM jsonb_populate_recordset(NULL::ref.name_alias, p->'ref'->'name_alias');
  DELETE FROM ref.power_exclusion;     INSERT INTO ref.power_exclusion     SELECT * FROM jsonb_populate_recordset(NULL::ref.power_exclusion, p->'ref'->'power_exclusion');
  DELETE FROM ref.admission_exception; INSERT INTO ref.admission_exception SELECT * FROM jsonb_populate_recordset(NULL::ref.admission_exception, p->'ref'->'admission_exception');
  DELETE FROM ref.builder_mic;         INSERT INTO ref.builder_mic         SELECT * FROM jsonb_populate_recordset(NULL::ref.builder_mic, p->'ref'->'builder_mic');
  DELETE FROM ref.distinct_designs;    INSERT INTO ref.distinct_designs    SELECT * FROM jsonb_populate_recordset(NULL::ref.distinct_designs, p->'ref'->'distinct_designs');
  out := out || jsonb_build_object('rule_tables', 'mirrored');

  -- 2. merges (duplicate boats BJ merged)
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'merges') AS x(t text, dup text, "into" text) LOOP
    SELECT entity_id INTO eid FROM core.entity WHERE entity_type = r.t AND label = r.dup AND merged_into IS NULL;
    kid := core.live_entity(r.t, r."into");
    IF eid IS NULL AND EXISTS (SELECT 1 FROM core.entity WHERE entity_type = r.t AND label = r.dup AND merged_into IS NOT NULL) THEN n_same := n_same + 1;
    ELSIF eid IS NULL OR kid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.dup || ' -> ' || r."into");
    ELSIF eid = kid THEN n_same := n_same + 1;
    ELSE PERFORM core.merge_entity(eid, kid, p_by, 'replay of a dev merge'); n_ok := n_ok + 1; END IF;
  END LOOP;
  out := out || jsonb_build_object('merges', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));

  -- 3. catalog: BJ's names, sail/power/skip and year splits, by builder + length + first year
  n_ok := 0; n_miss := 0;
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'catalog') AS x(builder text, length_ft int, year_min int, year_max int, boats int,
             median_len numeric, median_beam numeric, year_from int, year_to int, examples text, source text, status text,
             model_name text, design text, decided_by text) LOOP
    did := core.live_entity('design', r.design);
    IF r.design IS NOT NULL AND did IS NULL THEN n_miss := n_miss + 1; END IF;
    INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to,
                                    examples, source, status, model_name, design_id, decided_by, decided_at)
    VALUES (r.builder, r.length_ft, r.year_min, r.year_max, r.boats, r.median_len, r.median_beam, r.year_from, r.year_to,
            r.examples, r.source, r.status, r.model_name, did, coalesce(r.decided_by, p_by), now())
    ON CONFLICT (builder, length_ft, year_min) DO UPDATE SET year_max = EXCLUDED.year_max, status = EXCLUDED.status,
            model_name = EXCLUDED.model_name, design_id = coalesce(EXCLUDED.design_id, ref.design_cluster.design_id),
            decided_by = EXCLUDED.decided_by, decided_at = now()
      WHERE (ref.design_cluster.status, ref.design_cluster.model_name, ref.design_cluster.year_max, ref.design_cluster.design_id)
            IS DISTINCT FROM (EXCLUDED.status, EXCLUDED.model_name, EXCLUDED.year_max, coalesce(EXCLUDED.design_id, ref.design_cluster.design_id));
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('catalog', jsonb_build_object('groups', n_ok, 'design_not_found', n_miss));

  -- 4. facts: find the same fact (entity, attribute, value, source); give it dev's status. Curator-made facts are created if absent.
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'claims') AS x(t text, l text, attr text, value jsonb, url text, hash text, status text,
             "by" text, reason text, kind text, basis text, confidence text, note text, "from" date) LOOP
    eid := core.live_entity(r.t, r.l);
    IF eid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.entity (entity_type, label) VALUES (r.t, r.l) RETURNING entity_id INTO eid;
    END IF;
    IF eid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.l || ' / ' || r.attr); CONTINUE; END IF;
    sid := (SELECT source_id FROM bronze.source WHERE url IS NOT DISTINCT FROM r.url AND content_hash IS NOT DISTINCT FROM r.hash ORDER BY source_id LIMIT 1);
    SELECT claim_id, status INTO cid, cur FROM core.claim
     WHERE entity_id = eid AND attribute = r.attr AND value = r.value AND recorded_to IS NULL
       AND (source_id IS NOT DISTINCT FROM sid OR r.url IS NULL) ORDER BY claim_id LIMIT 1;
    IF cid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
      VALUES (eid, r.attr, r.value, daterange(r."from", NULL), sid, coalesce(r.basis, 'curator_observed'), p_by, 'curator',
              coalesce(r.confidence, 'curator_observed'), r.note)
      RETURNING claim_id, status INTO cid, cur;
    END IF;
    IF cid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.l || ' / ' || r.attr); CONTINUE; END IF;
    IF cur = r.status THEN n_same := n_same + 1; CONTINUE; END IF;
    PERFORM core.decide_claim(cid, r.status, coalesce(r."by", p_by), coalesce(r.reason, 'replay of a dev decision'));
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('facts', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));

  -- 5. links: same idea (from, to, type, role, source)
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'rels') AS x(ft text, fl text, tt text, tl text, rel text, role text, url text, hash text,
             status text, "by" text, reason text, kind text) LOOP
    fid := core.live_entity(r.ft, r.fl);
    tid := core.live_entity(r.tt, r.tl);
    IF r.kind = 'curator' THEN
      IF fid IS NULL THEN INSERT INTO core.entity (entity_type, label) VALUES (r.ft, r.fl) RETURNING entity_id INTO fid; END IF;
      IF tid IS NULL THEN INSERT INTO core.entity (entity_type, label) VALUES (r.tt, r.tl) RETURNING entity_id INTO tid; END IF;
    END IF;
    IF fid IS NULL OR tid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.fl || ' ' || r.rel || ' ' || r.tl); CONTINUE; END IF;
    sid := (SELECT source_id FROM bronze.source WHERE url IS NOT DISTINCT FROM r.url AND content_hash IS NOT DISTINCT FROM r.hash ORDER BY source_id LIMIT 1);
    SELECT rel_id, status INTO rid, cur FROM core.relationship
     WHERE from_entity = fid AND to_entity = tid AND rel_type = r.rel AND role IS NOT DISTINCT FROM r.role AND recorded_to IS NULL
     ORDER BY rel_id LIMIT 1;
    IF rid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, source_id, asserted_by, asserted_kind)
      VALUES (fid, tid, r.rel, r.role, sid, p_by, 'curator') RETURNING rel_id, status INTO rid, cur;
    END IF;
    IF rid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.fl || ' ' || r.rel || ' ' || r.tl); CONTINUE; END IF;
    IF cur = r.status THEN n_same := n_same + 1; CONTINUE; END IF;
    UPDATE core.relationship SET status = r.status, decided_by = coalesce(r."by", p_by), decided_at = clock_timestamp(),
           decision_reason = coalesce(r.reason, 'replay of a dev decision') WHERE rel_id = rid;
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('links', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));
  RETURN out;
END $$;

COMMENT ON FUNCTION core.replay_curation(jsonb, text) IS 'Re-applies a curation export (db/curation/export.sql) by natural keys; decision 71';
$FILE_TAG_46$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000038_curation_replay.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_47$
-- The Nala Project: migration 39 — "What owners have fitted, by class" (BJ Nov 27, 2026: "that is REAL value there, do that up").
-- Features buyers look for (Starlink, lithium, repower, new rigging...), found in saved listing pages by the equipment reader
-- (collector gear) and shown per class as "x of N listed hulls". Each found feature keeps the words it came from.
-- Patterns are case-insensitive regular expressions on the page's readable text; BJ can edit this table.

CREATE TABLE ref.equipment_feature (
    feature   text PRIMARY KEY,
    label     text NOT NULL,                 -- as shown on the Class Profile
    grp       text NOT NULL CHECK (grp IN ('upgrade','comfort','navigation','sail handling','power')),
    pattern   text NOT NULL,                 -- PostgreSQL / Rust regex, matched case-insensitively
    sort      int NOT NULL DEFAULT 100
);
INSERT INTO ref.equipment_feature (feature, label, grp, pattern, sort) VALUES
  ('repower',        'Repowered (new engine)',          'upgrade',       '\m(re-?powered|repower|new engine|engine replaced|replacement engine)\M', 10),
  ('new_rigging',    'Standing rigging renewed',        'upgrade',       '\m(new|replaced|renewed)\s+(standing\s+)?rigging\M|\mrigging\s+(replaced|renewed)\M', 20),
  ('new_sails',      'New sails',                       'upgrade',       '\mnew\s+(main|mainsail|genoa|jib|headsail|sails|sail inventory)\M', 30),
  ('lithium',        'Lithium batteries',               'power',         '\m(lithium|lifepo4)\M', 40),
  ('solar',          'Solar panels',                    'power',         '\msolar\s+(panel|panels|array|charging)\M', 50),
  ('generator',      'Generator',                       'power',         '\m(generator|genset)\M', 60),
  ('starlink',       'Starlink satellite internet',     'navigation',    '\mstarlink\M', 70),
  ('chartplotter',   'Chartplotter',                    'navigation',    '\m(chart\s?plotter|multi-?function display|mfd)\M', 80),
  ('radar',          'Radar',                           'navigation',    '\mradar\M', 90),
  ('ais',            'AIS',                             'navigation',    '\mAIS\M', 100),
  ('autopilot',      'Autopilot',                       'navigation',    '\m(auto\s?pilot|autohelm)\M', 110),
  ('electric_winch', 'Electric winches',                'sail handling', '\m(electric|powered)\s+(primary\s+|primaries\s+|halyard\s+|self-?tailing\s+)?winch(es)?\M', 120),
  ('furling_main',   'In-mast or in-boom furling main', 'sail handling', '\m(in-?mast|in-?boom)\s+furl|\mleisure\s?furl\M', 130),
  ('bow_thruster',   'Bow thruster',                    'sail handling', '\mbow\s+thruster\M', 140),
  ('watermaker',     'Watermaker',                      'comfort',       '\m(water\s?maker|desalinator)\M', 150),
  ('air_con',        'Air conditioning',                'comfort',       '\m(air[- ]?condition(ing|er)?|reverse[- ]cycle)\M', 160),
  ('heating',        'Cabin heating',                   'comfort',       '\m(diesel\s+heat(er|ing)?|cabin\s+heat(er|ing)|espar|webasto|eberspacher)\M', 170),
  ('refrigeration',  'Refrigeration',                   'comfort',       '\m(refrigerat(ion|or)|fridge|freezer)\M', 180),
  ('davits',         'Dinghy davits',                   'comfort',       '\mdavits?\M', 190);

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('feature', '{hull}', 'json', NULL, true, '{"feature", "label", "mention"}: a fitted feature named in a listing (ref.equipment_feature)')
ON CONFLICT (attribute) DO NOTHING;

-- modern-era makers buyers ask about (premium flag stays BJ's call)
INSERT INTO ref.equipment_maker (maker, category, aliases, note) VALUES
  ('Starlink', 'electronics', '{}', 'satellite internet'),
  ('Iridium', 'electronics', '{}', 'satellite phone'),
  ('Torqeedo', 'engines', '{}', 'electric propulsion'),
  ('Oceanvolt', 'engines', '{}', 'electric propulsion'),
  ('ePropulsion', 'engines', '{Epropulsion}', 'electric outboards'),
  ('Battle Born', 'electrical', '{"Battle Born Batteries"}', 'lithium batteries'),
  ('Lithionics', 'electrical', '{}', 'lithium batteries'),
  ('Balmar', 'electrical', '{}', 'alternators, regulators'),
  ('Northern Lights', 'electrical', '{}', 'generators'),
  ('Fischer Panda', 'electrical', '{}', 'generators')
ON CONFLICT (maker) DO NOTHING;
$FILE_TAG_47$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000039_fitted_features.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_48$
-- The Nala Project: migration 40 — "radar reflector" is not a radar (BJ Nov 27, 2026: "do migration 40").
-- A reflector is a passive metal target; only a radar set counts as the "Radar" feature.
UPDATE ref.equipment_feature SET pattern = '\mradar\M(?!\s+reflector)' WHERE feature = 'radar';

-- re-check every radar fact already found: keep it only if its page words still match without the reflector
SELECT core.decide_claim(c.claim_id, 'rejected', 'curator:bj', 'radar reflector is not a radar (migration 40)')
  FROM core.claim c
 WHERE c.attribute = 'feature' AND c.value->>'feature' = 'radar' AND c.recorded_to IS NULL AND c.status <> 'rejected'
   AND NOT (c.value->>'mention' ~* '\mradar\M(?!\s+reflector)');
$FILE_TAG_48$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000040_radar_reflector.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_49$
-- The Nala Project: migration 41 — curation replay finds registry hulls by their registry number (prod load, Nov 27).
-- A fleet hull's label carries the design known when it was created: "CHARLIE (Hinckley 37 1998) [USCG 1069167]" on dev,
-- "CHARLIE (design to choose 1998) [USCG 1069167]" on a fresh load where two catalog designs fit. Same boat, other label.
-- When no record has the exact label, a hull label ending in "[USCG n]" or "[Canada n]" matches the one live hull whose
-- label ends the same way; never a guess when there are several.
CREATE OR REPLACE FUNCTION core.live_entity(p_type text, p_label text) RETURNS uuid LANGUAGE sql STABLE AS $f$
  WITH RECURSIVE m AS (
    SELECT entity_id, merged_into, 0 AS hop FROM core.entity WHERE entity_type = p_type AND label = p_label
    UNION ALL
    SELECT e.entity_id, e.merged_into, m.hop + 1 FROM core.entity e JOIN m ON e.entity_id = m.merged_into WHERE m.hop < 10),
  exact AS (SELECT entity_id FROM m WHERE merged_into IS NULL ORDER BY hop LIMIT 1),
  k AS (SELECT substring(p_label from '\[(?:USCG|Canada) [^\]]+\]$') AS key WHERE p_type = 'hull'),
  by_key AS (SELECT min(e.entity_id::text)::uuid AS entity_id FROM core.entity e, k
              WHERE k.key IS NOT NULL AND e.entity_type = 'hull' AND e.merged_into IS NULL AND right(e.label, length(k.key)) = k.key
             HAVING count(*) = 1)
  SELECT coalesce((SELECT entity_id FROM exact), (SELECT entity_id FROM by_key WHERE NOT EXISTS (SELECT 1 FROM exact)))
$f$;
$FILE_TAG_49$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/migrations/20261127000041_replay_hull_registry_key.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_50$
-- Smoke test for migrations 1-4. Run via db/tests/run_smoke.sh, which wraps everything in BEGIN ... ROLLBACK.
INSERT INTO bronze.source (tag, kind, url, title, publisher, rights_note) VALUES
 ('SW','designer','https://stephenswaring.com/yachts/anna/','Anna','Stephens Waring','facts only'),
 ('MBZ','press','https://mainebiz.biz/article/lyman-morse-launches-new-breed-of-boat/','Lyman-Morse launches new breed of boat','Mainebiz','facts only'),
 ('LM-VID1','video','https://www.lymanmorse.com/project/anna/','Part 1: Planking ANNA','Lyman-Morse','link/embed only'),
 ('YW','press','https://www.yachtingworld.com/extraordinary-boats/anna-modern-classic-yacht-technology-124753','Anna (Yachting World)','Yachting World','facts only'),
 ('LRY-1980','registry','https://archive.org/details/lloyds-register-of-yachts-1980','Lloyd''s Register of Yachts 1980','Lloyd''s Register','public archive'),
 ('BBY-BRK','broker','https://brokerage.brooklinboatyard.com/','Brooklin Boat Yard brokerage','Brooklin Boat Yard','facts only');

CREATE TEMP TABLE ids (k text PRIMARY KEY, id uuid);
WITH ins AS (
  INSERT INTO core.entity (entity_type, label) VALUES
   ('party','Stephens Waring Yacht Design'),('party','Lyman-Morse Boatbuilding'),('design','ANNA (one-off 65)'),
   ('hull','ANNA (Lyman-Morse 2018)'),('hull','ANNA (Brooklin S&S 56, 2007)'),('hull','OLINA II (B-40, 1969)'),
   ('party','Henry R. Hinckley & Co.'),('design','Bermuda 40'),('party','William H. Tripp Jr.')
  RETURNING entity_id, label)
INSERT INTO ids SELECT label, entity_id FROM ins;

-- helper: claim insert by labels
CREATE TEMP TABLE src AS SELECT tag, source_id FROM bronze.source;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence)
SELECT i.id, v.attr, v.val::jsonb, v.vp::daterange, s.source_id, v.loc, v.ev, v.basis, v.by, v.kind, v.conf
FROM (VALUES
 ('Stephens Waring Yacht Design','party_name','"Stephens Waring Yacht Design"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('Stephens Waring Yacht Design','party_kind','"firm"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('Lyman-Morse Boatbuilding','party_name','"Lyman-Morse Boatbuilding"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('ANNA (one-off 65)','design_name','"ANNA"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('ANNA (Lyman-Morse 2018)','name','"ANNA"','[2018-04-02,)','MBZ',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','launched_on','"2017-01-01"','(,)','SW','spec table "launch 2017"','text','designed','extractor:v0','agent','single_source'),
 ('ANNA (Lyman-Morse 2018)','launched_on','"2018-04-02"','(,)','MBZ','para 1','text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','year_built','2018','(,)','YW','Specification','text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','build_country','"US"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','build_area','"ME"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','loa_ft','65.5','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','lwl_ft','47.83','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','beam_ft','16.83','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','displacement_lb','57000','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','sail_area_sqft','2040','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','construction_detail','"wood cold-molded, aramid-fiber infused"','(,)','LM-VID1','t=00:01:17','video','curator_observed','curator:bernard','curator','curator_observed'),
 ('ANNA (Brooklin S&S 56, 2007)','name','"ANNA"','(,)','BBY-BRK',NULL,'text',NULL,'extractor:v0','agent','broker_claimed'),
 ('ANNA (Brooklin S&S 56, 2007)','year_built','2007','(,)','BBY-BRK',NULL,'text',NULL,'extractor:v0','agent','broker_claimed'),
 ('OLINA II (B-40, 1969)','name','"OLINA II"','(,)','LRY-1980','line 37164','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','former_name','"ARCTURUS"','(,)','LRY-1980','line 37165','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','official_number','"520884"','(,)','LRY-1980','line 37166','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','year_built','1969','(,)','LRY-1980','line 37166','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('Henry R. Hinckley & Co.','party_name','"Henry R. Hinckley & Co."','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('Bermuda 40','design_name','"Bermuda 40"','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('Bermuda 40','brand','"Hinckley"','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('William H. Tripp Jr.','party_name','"William H. Tripp Jr."','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source')
) AS v(lbl, attr, val, vp, tag, loc, ev, basis, by, kind, conf)
JOIN ids i ON i.k = v.lbl JOIN src s ON s.tag = v.tag;

SELECT core.decide_claim(claim_id, 'accepted', 'curator:bernard', 'smoke test')
  FROM core.claim WHERE NOT (attribute = 'launched_on' AND value_text = '2017-01-01')
                    AND entity_id <> (SELECT id FROM ids WHERE k = 'OLINA II (B-40, 1969)');
SELECT core.decide_claim(claim_id, 'rejected', 'curator:bernard', 'launch-day press, builder and YW all say 2018')
  FROM core.claim WHERE attribute = 'launched_on' AND value_text = '2017-01-01';

DO $$ BEGIN
  UPDATE core.claim SET status = 'accepted' WHERE attribute = 'launched_on' AND value_text = '2017-01-01';
  RAISE EXCEPTION 'FAIL: overlapping accepted claim allowed';
EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: second accepted launch date refused (exclusion constraint)'; END $$;
DO $$ BEGIN
  UPDATE core.claim SET value = '66'::jsonb WHERE attribute = 'loa_ft';
  RAISE EXCEPTION 'FAIL: claim value changed';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: claim value is immutable'; END $$;
DO $$ BEGIN
  DELETE FROM core.change_log WHERE log_id = (SELECT min(log_id) FROM core.change_log);
  RAISE EXCEPTION 'FAIL: change log row deleted';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: change log is append-only'; END $$;
DO $$ BEGIN
  INSERT INTO core.claim (entity_id, attribute, value) SELECT id, 'loa_ft', '"sixty-five"' FROM ids WHERE k LIKE 'ANNA (Lyman%';
  RAISE EXCEPTION 'FAIL: text accepted for a number';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: datatype checked against the attribute catalog'; END $$;

SELECT clock_timestamp() AS t1 \gset
SELECT pg_sleep(0.2);
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, basis)
SELECT id, 'loa_ft', '65.6', (SELECT source_id FROM src WHERE tag='YW'), 'curator:bernard', 'curator', 'curator_observed', 'measured'
  FROM ids WHERE k = 'ANNA (Lyman-Morse 2018)';
SELECT core.decide_claim(max(claim_id), 'accepted', 'curator:bernard', 'hypothetical re-measure (test)') FROM core.claim WHERE attribute='loa_ft';
SELECT 'as of t1 (before correction)' AS view, value_text AS loa_ft FROM core.claims_as_of(:'t1'::timestamptz) c
  JOIN ids i ON i.id = c.entity_id WHERE i.k = 'ANNA (Lyman-Morse 2018)' AND c.attribute = 'loa_ft'
UNION ALL
SELECT 'now', value_text FROM gold.claim_current c JOIN ids i ON i.id = c.entity_id
 WHERE i.k = 'ANNA (Lyman-Morse 2018)' AND c.attribute = 'loa_ft';

INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, source_id, asserted_by, confidence)
SELECT (SELECT id FROM ids WHERE k=f), (SELECT id FROM ids WHERE k=t), rt, rl, (SELECT source_id FROM src WHERE tag=tg), 'extractor:v0', 'multi_source'
FROM (VALUES ('Stephens Waring Yacht Design','ANNA (one-off 65)','designed','lead','SW'),
             ('ANNA (Lyman-Morse 2018)','ANNA (one-off 65)','instance_of_design',NULL,'SW'),
             ('ANNA (Lyman-Morse 2018)','Lyman-Morse Boatbuilding','hull_built_by',NULL,'YW'),
             ('William H. Tripp Jr.','Bermuda 40','designed','lead','LRY-1980'),
             ('OLINA II (B-40, 1969)','Bermuda 40','instance_of_design',NULL,'LRY-1980'),
             ('OLINA II (B-40, 1969)','Henry R. Hinckley & Co.','hull_built_by',NULL,'LRY-1980')) v(f,t,rt,rl,tg);
UPDATE core.relationship SET status='accepted', decided_by='curator:bernard', decided_at=now();
SELECT name, launched_on, year_built, loa_ft, lwl_ft, beam_ft, displacement_lb, sail_area_sqft, construction_detail,
       design_name, designers, builders, hull_speed_kn, d_l, sa_d, csf, comfort_ratio, origin_rank, origin_in_scope, banned_brand
  FROM gold.hull WHERE label = 'ANNA (Lyman-Morse 2018)';
SELECT label, name, year_built FROM gold.hull WHERE name = 'ANNA' ORDER BY year_built;

SELECT item, label, what, value, confidence, locator, source, conflicts FROM gold.curator_queue ORDER BY label, what;

SELECT core.rebuild_graph();
SET search_path = ag_catalog, "$user", public;
SELECT * FROM cypher('nala', $$ MATCH (p:Party)-[:DESIGNED]->(d:Design)<-[:INSTANCE_OF_DESIGN]-(h:Hull)
                               RETURN p.label, d.label, h.label $$) AS (designer agtype, design agtype, hull agtype);
RESET search_path;

SELECT event_type, count(*) FROM core.change_log GROUP BY 1 ORDER BY 2 DESC;
$FILE_TAG_50$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/smoke_test.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_51$
BEGIN;
WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES
  ('party','Brooklin Boat Yard'),('party','Hinckley Yacht Services (Southwest Harbor)'),('party','Field storage (example)'),
  ('hull','ANNA (Brooklin S&S 56, 2007)'),('hull','B-40 cared for'),('hull','B-40 neglected') RETURNING entity_id,label)
SELECT * INTO TEMP ids FROM e;
CREATE TEMP VIEW i AS SELECT label, entity_id FROM ids;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, asserted_by, asserted_kind, confidence)
SELECT (SELECT entity_id FROM i WHERE label=l), a, v::jsonb, vp::daterange, 'curator:bernard','curator','single_source' FROM (VALUES
 ('Brooklin Boat Yard','party_name','"Brooklin Boat Yard"','(,)'),
 ('Brooklin Boat Yard','yard_capability','"build_wood"','[1960-01-01,)'),
 ('Brooklin Boat Yard','yard_capability','"restoration_wood"','[1960-01-01,)'),
 ('Brooklin Boat Yard','yard_capability','"brokerage"','(,)'),
 ('Brooklin Boat Yard','yard_capability','"design_office"','[1960-01-01,2000-01-01)'),
 ('Brooklin Boat Yard','wood_authority','true','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','party_name','"Hinckley Yacht Services, Southwest Harbor"','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','storage_type_offered','"indoor_climate_controlled"','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','pm_program','true','(,)'),
 ('Field storage (example)','party_name','"Field storage (example)"','(,)'),
 ('ANNA (Brooklin S&S 56, 2007)','name','"ANNA"','(,)'),
 ('B-40 cared for','name','"CARED-FOR B-40"','(,)'),
 ('B-40 neglected','name','"NEGLECTED B-40"','(,)')
) t(l,a,v,vp);
UPDATE core.claim SET status='accepted', decided_by='curator:bernard', decided_at=now(), accepted_at=now();
INSERT INTO core.relationship (from_entity,to_entity,rel_type,role,valid_period,asserted_by,status,decided_by,decided_at)
SELECT (SELECT entity_id FROM i WHERE label=f),(SELECT entity_id FROM i WHERE label=t),rt,rl,vp::daterange,'test','accepted','curator:bernard',now()
FROM (VALUES
 ('ANNA (Brooklin S&S 56, 2007)','Brooklin Boat Yard','hull_built_by',NULL,'[2005-01-01,2007-06-01)'),
 ('B-40 cared for','Hinckley Yacht Services (Southwest Harbor)','stored_at','indoor_climate_controlled','[2012-10-01,)'),
 ('B-40 cared for','Hinckley Yacht Services (Southwest Harbor)','maintained_by','pm_program','[2012-10-01,)'),
 ('B-40 neglected','Field storage (example)','stored_at','shrink_wrapped_outdoor','[2018-10-01,)')) v(f,t,rt,rl,vp);
SELECT name, capabilities, wood_authority, hulls_built, restorations FROM gold.yard ORDER BY name;
SELECT name, winters_documented, winters_indoor, winters_climate_controlled, winters_with_pm, latest_yard, care_score
  FROM gold.hull_care ORDER BY care_score DESC;
DO $$ BEGIN
  INSERT INTO core.relationship (from_entity,to_entity,rel_type,role) SELECT (SELECT entity_id FROM ids WHERE label='B-40 neglected'),(SELECT entity_id FROM ids WHERE label='Field storage (example)'),'stored_at','garage';
  RAISE NOTICE 'FAIL';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: unknown storage type refused'; END $$;
ROLLBACK;
$FILE_TAG_51$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0005_yards.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_52$
-- Run inside BEGIN ... ROLLBACK (db/tests/run_one.sh). Checks migration 10.
SELECT alias, canonical, status FROM ref.name_alias WHERE kind='designer' AND alias IN ('c.w. paine','MCCURDY AND RHODES','tripp');
DO $$ BEGIN
  UPDATE ref.name_alias SET status='confirmed' WHERE alias='Chuck Paine';
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: confirm needs confirmed_by';
END $$;
SELECT count(*) AS rows FROM ref.name_alias;
$FILE_TAG_52$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0010_name_alias.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_53$
-- Run inside BEGIN ... ROLLBACK (db/tests/run_one.sh). Checks migration 12.
CREATE TEMP TABLE t AS
WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES ('party','Chuck Paine'),('party','Hinckley'),('party','Royal Yacht Club X'),('party','Marina Y')
           RETURNING entity_id, label) SELECT * FROM e;
INSERT INTO core.claim (entity_id, attribute, value)
SELECT entity_id, a, v::jsonb FROM t JOIN (VALUES
 ('Chuck Paine','party_name','"Chuck Paine"'),('Chuck Paine','party_role','"naval_architect"'),
 ('Hinckley','party_name','"Hinckley"'),('Hinckley','party_role','"builder"'),('Hinckley','party_role','"yard"'),('Hinckley','party_role','"marina"'),
 ('Hinckley','slips','120'),
 ('Royal Yacht Club X','party_name','"Royal Yacht Club X"'),('Royal Yacht Club X','party_role','"yacht_club"'),
 ('Marina Y','party_name','"Marina Y"'),('Marina Y','party_role','"marina"')) x(l,a,v) ON x.l = t.label;
SELECT count(*) AS accepted FROM (SELECT core.decide_claim(claim_id,'accepted','curator:bj','test') FROM core.claim WHERE status='proposed') s;
SELECT name, aliases FROM gold.naval_architect;
SELECT name, aliases FROM gold.builder;
SELECT name FROM gold.yacht_club;
SELECT name, slips FROM gold.marina ORDER BY name;
DO $$ BEGIN
  INSERT INTO core.claim (entity_id, attribute, value) SELECT entity_id,'party_role','"pirate"' FROM t LIMIT 1;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM LIKE 'guard missing' THEN RAISE; END IF; RAISE NOTICE 'PASS: %', SQLERRM;
END $$;
INSERT INTO member.customer (email, name) VALUES ('buyer@example.com','Test Buyer');
INSERT INTO member.purchase (customer_id, product, boat_query, amount)
  SELECT customer_id,'pedigree_search','Bermuda 40 hull 87', 49.00 FROM member.customer;
INSERT INTO member.payment_ref (customer_id, purchase_id, kind, provider_ref, status, amount, currency)
  SELECT c.customer_id, p.purchase_id, 'checkout_session','cs_test_a1B2c3','complete',49.00,'USD' FROM member.customer c, member.purchase p;
SELECT product, amount, status FROM member.purchase;
DO $$ BEGIN
  INSERT INTO member.purchase (customer_id, product, boat_query, amount)
    SELECT customer_id,'pedigree_search','4242 4242 4242 4242', 1 FROM member.customer;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: card number refused in free text';
END $$;
DO $$ BEGIN
  INSERT INTO member.payment_ref (customer_id, purchase_id, kind, provider_ref, status)
    SELECT c.customer_id, p.purchase_id, 'payment_intent','4242424242424242','x' FROM member.customer c, member.purchase p;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: payment_ref accepts Stripe IDs only';
END $$;
$FILE_TAG_53$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0012_lookups_members.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_54$
CREATE TEMP TABLE t AS WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES ('party','Test Brokerage'),('listing','L1'),('listing','L2') RETURNING entity_id,label) SELECT * FROM e;
INSERT INTO core.claim (entity_id, attribute, value, valid_period) SELECT entity_id,a,v::jsonb,'(,)' FROM t JOIN (VALUES
 ('Test Brokerage','party_name','"Test Brokerage"'),('Test Brokerage','party_role','"brokerage"'),
 ('L1','listing_status','"active"'),('L1','ask_price','{"amount":"189384.50","currency":"USD"}'),
 ('L2','listing_status','"active"'),('L2','ask_price','{"amount":"30000.00","currency":"USD"}')) x(l,a,v) ON x.l=t.label;
SELECT count(*) FROM (SELECT core.decide_claim(claim_id,'accepted','curator:bj','test') FROM core.claim WHERE status='proposed' AND entity_id IN (SELECT entity_id FROM t)) s;
INSERT INTO core.relationship (from_entity,to_entity,rel_type,status) SELECT l.entity_id,b.entity_id,'listed_by','accepted' FROM t l, t b WHERE l.label LIKE 'L%' AND b.label='Test Brokerage';
SELECT name, listings, active, sold, lowest_ask, highest_ask FROM gold.brokerage WHERE name='Test Brokerage';
$FILE_TAG_54$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0015_brokerage.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_55$
-- Test migration 18 inside run_one.sh's transaction (rolled back): run it, then show results and prove the guard is back.
SELECT count(*) FILTER (WHERE tag LIKE 'HYB-%') AS hinckley_tagged, count(*) FILTER (WHERE tag IS NULL) AS untagged FROM bronze.source;
SELECT url, tag FROM bronze.source WHERE tag LIKE 'HYB-%' ORDER BY url LIMIT 3;
SELECT tgenabled AS guard_enabled FROM pg_trigger WHERE tgname = 'source_no_update';
SAVEPOINT s;
DO $$ BEGIN
  BEGIN UPDATE bronze.source SET tag = 'X' WHERE source_id = (SELECT min(source_id) FROM bronze.source);
        RAISE EXCEPTION 'GUARD OFF';
  EXCEPTION WHEN others THEN RAISE NOTICE 'guard still blocks updates: %', SQLERRM; END;
END $$;
$FILE_TAG_55$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0018_backfill_tags.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_56$
-- Test migration 19 inside run_one.sh's transaction (rolled back).
SELECT site, verdict FROM ref.site_policy WHERE site = 'https://www.dco.uscg.mil';
-- No person-name or address columns may exist
SELECT count(*) AS person_or_address_columns FROM information_schema.columns
 WHERE table_schema = 'bronze' AND table_name = 'uscg_vessel'
   AND (column_name ~ 'person|first|last|address|postal|zip|middle|suffix' OR column_name IN ('city','state'));
INSERT INTO bronze.uscg_snapshot (snapshot, file_name, sha256, rows_read, rows_kept) VALUES ('2026-11','test.txt','x',2,1);
INSERT INTO bronze.uscg_vessel (snapshot, vessel_id, official_number, vessel_name, build_year, builder, hailing_port, hailing_port_state, owner_org_name, endorsements)
VALUES ('2026-11','V1','123456','DEUX BELLES',1972,'HINCKLEY CO','WILMINGTON','DE','BELLES CHARTER LLC','Coastwise Unrestricted, Recreation');
SELECT vessel_name, official_number, hailing_port || ', ' || hailing_port_state AS port, owner_org_name, endorsements
  FROM bronze.uscg_vessel WHERE build_year = 1972 AND regexp_replace(upper(vessel_name),'[^A-Z0-9]','','g') = 'DEUXBELLES';
$FILE_TAG_56$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0019_uscg.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_57$
-- Test migration 20 inside run_one.sh's transaction (rolled back): merge Wellington BELLE into Hinckley Belle.
SELECT core.merge_entity(
  (SELECT entity_id FROM core.entity WHERE entity_type='hull' AND label LIKE 'BELLE (Morris 36 2006) [Wellington%'),
  (SELECT entity_id FROM core.entity WHERE entity_type='hull' AND label LIKE 'Belle (Morris 36 2006) [Hinckley%'),
  'curator:test', 'same boat, two brokers') AS result;
-- survivor: its listings and facts now
SELECT r.rel_type, e.label FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity
 WHERE r.to_entity = (SELECT entity_id FROM core.entity WHERE label LIKE 'Belle (Morris 36 2006) [Hinckley%')
   AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL;
SELECT attribute, value_text, status FROM core.claim
 WHERE entity_id = (SELECT entity_id FROM core.entity WHERE label LIKE 'Belle (Morris 36 2006) [Hinckley%')
   AND recorded_to IS NULL ORDER BY attribute, status;
-- the duplicate: nothing current left, merged_into set, logged
SELECT (SELECT count(*) FROM core.claim WHERE entity_id = e.entity_id AND recorded_to IS NULL) AS current_claims,
       merged_into IS NOT NULL AS merged,
       (SELECT count(*) FROM core.change_log WHERE entity_id = e.entity_id AND event_type = 'entities_merged') AS logged
  FROM core.entity e WHERE label LIKE 'BELLE (Morris 36 2006) [Wellington%';
$FILE_TAG_57$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0020_merge.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_58$
-- Test migration 22 inside run_one.sh's transaction (rolled back).
SELECT mic, builder, seen, left(example, 32) AS uscg_spelling FROM ref.builder_mic ORDER BY builder, mic;
SELECT count(*) AS person_or_address_columns FROM information_schema.columns
 WHERE table_schema = 'bronze' AND table_name = 'registry_vessel' AND column_name ~ 'person|first|last|address|postal|owner';
$FILE_TAG_58$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0022_registries.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_59$
-- Test migrations 22 + 23 together inside run_one.sh's transaction (rolled back).
SELECT status, count(*), string_agg(mic, ' ' ORDER BY mic) FROM ref.builder_mic GROUP BY status ORDER BY status;
SELECT site, verdict FROM ref.site_policy WHERE site = 'https://open.canada.ca';
$FILE_TAG_59$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0023_codes.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_60$
-- Test migration 24 + the catalog cluster query (rolled back by run_one.sh)
SELECT kind, count(*) FROM ref.power_exclusion GROUP BY 1;
SELECT count(*) groups, sum(boats) boats FROM (

WITH snap AS (SELECT (SELECT max(snapshot) FROM bronze.uscg_snapshot) s),
hull_design AS MATERIALIZED (
  SELECT h.entity_id hull, r.to_entity design FROM core.entity h
    JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
   WHERE h.entity_type = 'hull' AND h.merged_into IS NULL),
num AS MATERIALIZED (SELECT entity_id, attribute, value_num FROM core.claim WHERE recorded_to IS NULL AND status <> 'rejected' AND attribute IN ('loa_ft','beam_ft')),
matched AS MATERIALIZED (
  SELECT hd.design, v.length_ft len, v.breadth_ft beam FROM hull_design hd
    JOIN core.claim c ON c.entity_id = hd.hull AND c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status <> 'rejected'
    JOIN bronze.uscg_vessel v ON v.official_number = c.value_text AND v.snapshot = (SELECT s FROM snap)),
profile_h AS MATERIALIZED (
  SELECT d.entity_id design, d.label,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY len)  FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'loa_ft')) plen,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY beam) FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'beam_ft')) pbeam,
         (SELECT array_agg(DISTINCT x) FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
            JOIN core.entity p ON p.entity_id = b.to_entity
            CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                                 WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY(a.canonical)) z(x)
           WHERE hd.design = d.entity_id) builders,
         (SELECT CASE WHEN count(DISTINCT b.to_entity) = 1 THEN min(b.to_entity::text) END FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
           WHERE hd.design = d.entity_id) builder_id
    FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL),
-- Designs BJ named in the design catalog (decision 57): the cluster's registered size and its builder
profile AS MATERIALIZED (
  SELECT * FROM profile_h
  UNION ALL
  SELECT dc.design_id, d.label, dc.median_len::float8, dc.median_beam::float8,
         (SELECT array_agg(DISTINCT x) FROM (SELECT dc.builder UNION SELECT a.alias FROM ref.name_alias a
                                              WHERE a.kind = 'builder' AND a.status = 'confirmed' AND dc.builder = ANY(a.canonical)) z(x)),
         (SELECT min(p.entity_id::text) FROM core.entity p WHERE p.entity_type = 'party' AND p.label = dc.builder AND p.merged_into IS NULL)
    FROM ref.design_cluster dc JOIN core.entity d ON d.entity_id = dc.design_id AND d.merged_into IS NULL
   WHERE dc.status = 'sail')

, tracked AS MATERIALIZED (           -- our builders and every confirmed spelling, normalized
  SELECT DISTINCT p.label AS builder, regexp_replace(upper(x), '[^A-Z0-9]', '', 'g') AS spelling
    FROM core.entity p
    CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                         WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)) z(x)
   WHERE p.entity_type = 'party' AND p.merged_into IS NULL
     AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'hull_built_by'
                    AND r.recorded_to IS NULL AND r.status <> 'rejected')
     AND length(regexp_replace(upper(x), '[^A-Z0-9]', '', 'g')) >= 4),
boats AS MATERIALIZED (
  SELECT u.vessel_name, u.length_ft, u.breadth_ft, u.build_year,
         coalesce(bm.builder,
                  (SELECT t.builder FROM tracked t
                    WHERE regexp_replace(upper(coalesce(u.builder, '') || coalesce(u.shipyard, '')), '[^A-Z0-9]', '', 'g')
                          LIKE '%' || t.spelling || '%'
                    ORDER BY length(t.spelling) DESC LIMIT 1)) AS builder
    FROM bronze.uscg_vessel u
    LEFT JOIN ref.builder_mic bm ON bm.status = 'confirmed'
         AND bm.mic = left(upper(regexp_replace(coalesce(u.hin, ''), '[^A-Za-z0-9]', '', 'g')), 3)
   WHERE u.snapshot = (SELECT s FROM snap) AND u.length_ft BETWEEN 20 AND 120
     AND NOT EXISTS (SELECT 1 FROM ref.banned_brand bb
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '')) LIKE '%' || upper(bb.brand::text) || '%')
     -- power brands are out (BJ): Hunt, Grand Banks, Fleming, Palm Beach, Talaria …
     AND NOT EXISTS (SELECT 1 FROM ref.power_exclusion pe
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '') || ' ' || coalesce(u.vessel_name, ''))
                            ~* ('\m' || pe.name::text || '\M'))),
clusters AS (
  SELECT builder, round(length_ft)::int AS length_ft,
         percentile_cont(.5) WITHIN GROUP (ORDER BY length_ft) AS median_len,
         percentile_cont(.5) WITHIN GROUP (ORDER BY breadth_ft) AS median_beam,
         min(build_year) AS year_from, max(build_year) AS year_to, count(*) AS boats,
         (array_agg(vessel_name ORDER BY build_year) FILTER (WHERE vessel_name IS NOT NULL))[1:5] AS examples
    FROM boats WHERE builder IS NOT NULL
   GROUP BY 1, 2 HAVING count(*) >= 3)
SELECT c.builder, c.length_ft, round(c.median_len::numeric, 1)::float8 AS median_len, round(c.median_beam::numeric, 1)::float8 AS median_beam,
       c.year_from, c.year_to, c.boats::int, array_to_string(c.examples, ', ') AS examples,
       (SELECT string_agg(DISTINCT p.label, ' / ') FROM profile_h p
         WHERE c.builder = ANY (p.builders) AND p.plen IS NOT NULL AND abs(p.plen - c.median_len) <= 1.0) AS existing
  FROM clusters c ORDER BY 1, 2
) z;
SELECT 'HUNTRESS' ~* ('\mHunt\M') AS huntress_matches_hunt, 'HUNT YACHTS' ~* ('\mHunt\M') AS hunt_yachts_matches;
$FILE_TAG_60$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0024_catalog.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_61$
-- Test migration 25 (rolled back): split Hinckley 36 at 1990, recount per era, Nordhavn exception
SELECT ref.split_design_cluster((SELECT cluster_id FROM ref.design_cluster WHERE builder='Hinckley' AND length_ft=36), 1990, 'test');
SELECT builder, length_ft, year_min, boats, year_from, year_to FROM (

WITH snap AS (SELECT (SELECT max(snapshot) FROM bronze.uscg_snapshot) s),
hull_design AS MATERIALIZED (
  SELECT h.entity_id hull, r.to_entity design FROM core.entity h
    JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
   WHERE h.entity_type = 'hull' AND h.merged_into IS NULL),
num AS MATERIALIZED (SELECT entity_id, attribute, value_num FROM core.claim WHERE recorded_to IS NULL AND status <> 'rejected' AND attribute IN ('loa_ft','beam_ft')),
matched AS MATERIALIZED (
  SELECT hd.design, v.length_ft len, v.breadth_ft beam FROM hull_design hd
    JOIN core.claim c ON c.entity_id = hd.hull AND c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status <> 'rejected'
    JOIN bronze.uscg_vessel v ON v.official_number = c.value_text AND v.snapshot = (SELECT s FROM snap)),
profile_h AS MATERIALIZED (
  SELECT d.entity_id design, d.label,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY len)  FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'loa_ft')) plen,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY beam) FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'beam_ft')) pbeam,
         (SELECT array_agg(DISTINCT x) FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
            JOIN core.entity p ON p.entity_id = b.to_entity
            CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                                 WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY(a.canonical)) z(x)
           WHERE hd.design = d.entity_id) builders,
         (SELECT CASE WHEN count(DISTINCT b.to_entity) = 1 THEN min(b.to_entity::text) END FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
           WHERE hd.design = d.entity_id) builder_id,
         0 AS ymin, 9999 AS ymax
    FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL),
-- Designs BJ named in the design catalog (decision 57): the cluster's registered size and its builder
profile AS MATERIALIZED (
  SELECT * FROM profile_h
  UNION ALL
  SELECT dc.design_id, d.label, dc.median_len::float8, dc.median_beam::float8,
         (SELECT array_agg(DISTINCT x) FROM (SELECT dc.builder UNION SELECT a.alias FROM ref.name_alias a
                                              WHERE a.kind = 'builder' AND a.status = 'confirmed' AND dc.builder = ANY(a.canonical)) z(x)),
         (SELECT min(p.entity_id::text) FROM core.entity p WHERE p.entity_type = 'party' AND p.label = dc.builder AND p.merged_into IS NULL),
         dc.year_min, dc.year_max
    FROM ref.design_cluster dc JOIN core.entity d ON d.entity_id = dc.design_id AND d.merged_into IS NULL
   WHERE dc.status = 'sail')

, tracked AS MATERIALIZED (           -- our builders and every confirmed spelling, normalized
  SELECT DISTINCT p.label AS builder, regexp_replace(upper(x), '[^A-Z0-9]', '', 'g') AS spelling
    FROM core.entity p
    CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                         WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)) z(x)
   WHERE p.entity_type = 'party' AND p.merged_into IS NULL
     AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'hull_built_by'
                    AND r.recorded_to IS NULL AND r.status <> 'rejected')
     AND length(regexp_replace(upper(x), '[^A-Z0-9]', '', 'g')) >= 4),
boats AS MATERIALIZED (
  SELECT u.vessel_name, u.length_ft, u.breadth_ft, u.build_year,
         coalesce(bm.builder,
                  (SELECT t.builder FROM tracked t
                    WHERE regexp_replace(upper(coalesce(u.builder, '') || coalesce(u.shipyard, '')), '[^A-Z0-9]', '', 'g')
                          LIKE '%' || t.spelling || '%'
                    ORDER BY length(t.spelling) DESC LIMIT 1)) AS builder
    FROM bronze.uscg_vessel u
    LEFT JOIN ref.builder_mic bm ON bm.status = 'confirmed'
         AND bm.mic = left(upper(regexp_replace(coalesce(u.hin, ''), '[^A-Za-z0-9]', '', 'g')), 3)
   WHERE u.snapshot = (SELECT s FROM snap) AND u.length_ft BETWEEN 20 AND 120
     AND NOT EXISTS (SELECT 1 FROM ref.banned_brand bb
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '')) LIKE '%' || upper(bb.brand::text) || '%')
     -- power brands are out (BJ): Hunt, Grand Banks, Fleming, Palm Beach, Talaria …
     AND NOT EXISTS (SELECT 1 FROM ref.power_exclusion pe
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '') || ' ' || coalesce(u.vessel_name, ''))
                            ~* ('\m' || pe.name::text || '\M')
                      AND NOT EXISTS (SELECT 1 FROM unnest(string_to_array(coalesce(pe.except_when, ''), ',')) w
                                       WHERE trim(w) <> '' AND upper(coalesce(u.builder || ' ' || coalesce(u.shipyard, '') || ' ' || coalesce(u.vessel_name, ''), '')) LIKE '%' || upper(trim(w)) || '%'))),
-- each boat falls in the era of its group (groups split by year, migration 25); unsplit groups are era 0
era AS MATERIALIZED (
  SELECT b.*, round(b.length_ft)::int AS ft,
         coalesce((SELECT dc.year_min FROM ref.design_cluster dc
                    WHERE dc.builder = b.builder AND dc.length_ft = round(b.length_ft)::int
                      AND coalesce(b.build_year, 0) BETWEEN dc.year_min AND dc.year_max
                    ORDER BY dc.year_min DESC LIMIT 1), 0) AS year_min
    FROM boats b WHERE b.builder IS NOT NULL),
clusters AS (
  SELECT builder, ft AS length_ft, year_min,
         percentile_cont(.5) WITHIN GROUP (ORDER BY length_ft) AS median_len,
         percentile_cont(.5) WITHIN GROUP (ORDER BY breadth_ft) AS median_beam,
         min(build_year) AS year_from, max(build_year) AS year_to, count(*) AS boats,
         (array_agg(vessel_name ORDER BY build_year) FILTER (WHERE vessel_name IS NOT NULL))[1:5] AS examples
    FROM era
   GROUP BY 1, 2, 3 HAVING count(*) >= 3 OR year_min > 0)
SELECT c.builder, c.length_ft, c.year_min, round(c.median_len::numeric, 1)::float8 AS median_len, round(c.median_beam::numeric, 1)::float8 AS median_beam,
       c.year_from, c.year_to, c.boats::int, array_to_string(c.examples, ', ') AS examples,
       (SELECT string_agg(DISTINCT p.label, ' / ') FROM profile_h p
         WHERE c.builder = ANY (p.builders) AND p.plen IS NOT NULL AND abs(p.plen - c.median_len) <= 1.0) AS existing
  FROM clusters c ORDER BY 1, 2, 3
) z WHERE builder='Hinckley' AND length_ft=36;
SELECT name, except_when FROM ref.power_exclusion WHERE name='Nordhavn';
$FILE_TAG_61$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0025_split.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_62$
-- Test migration 26 (rolled back)
INSERT INTO bronze.image (sha256, depicts, kind, subject, source, local_path, license) VALUES ('x','sistership','brochure','Hinckley Bermuda 40','Wikimedia Commons','bronze_local/images/x.jpg','Public domain');
SELECT subject, depicts, kind, license, status FROM bronze.image;
SAVEPOINT s;
DO $$ BEGIN INSERT INTO bronze.image (sha256, depicts, kind, subject, source, local_path, license) VALUES ('y','sistership','photo','X','broker','p','All rights reserved'); RAISE NOTICE 'BAD: accepted'; EXCEPTION WHEN check_violation THEN RAISE NOTICE 'good: an all-rights-reserved image is refused'; END $$;
$FILE_TAG_62$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0026_images.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_63$
-- Test migration 27 (rolled back)
SELECT fe.label AS from_, r.rel_type, te.label AS to_, r.status FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity JOIN core.entity te ON te.entity_id = r.to_entity
 WHERE fe.label IN ('Robert Perry','Valiant 40','Valiant 42','Valiant 32') AND r.recorded_to IS NULL ORDER BY 1, 3;
SELECT subject, design_id IS NOT NULL AS linked FROM bronze.image WHERE subject = 'Valiant 40';
SELECT mic, builder, status FROM ref.builder_mic WHERE mic = 'VAL';
$FILE_TAG_63$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0027_perry_valiant.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_64$
-- Test migration 28 (rolled back)
SELECT builder, length_ft, coalesce(model_name,'-') model, status, decided_by FROM ref.design_cluster
 WHERE median_len < 35.5 AND builder !~* '(morris|shannon|hinckley)' ORDER BY builder, length_ft;
SELECT subject, status, count(*) FROM bronze.image WHERE subject = 'Sabre 28' GROUP BY 1, 2;
SELECT ref.size_admitted('Sabre Yachts','Sabre 28',28.4) AS sabre28, ref.size_admitted('Sabre Yachts','Sabre 34',33.7) AS sabre34,
       ref.size_admitted('Morris Yachts','Morris Frances',26.3) AS frances, ref.size_admitted('Sabre Yachts','Sabre 38',37.8) AS sabre38;
$FILE_TAG_64$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0028_size.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_65$
-- Test migration 29 on the real data (rolled back): what the policy would accept, and what is left
SELECT * FROM core.auto_review('rule:test');
SELECT 'facts still to review' AS what, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'links still to review', count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL;
SELECT attribute, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL GROUP BY 1 ORDER BY 2 DESC LIMIT 8;
$FILE_TAG_65$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0029_auto_review.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_66$
-- Test migration 30 on the real data (rolled back), incl. the SW52 -> SW51 merge
SELECT * FROM core.auto_review('rule:test');
SELECT 'facts still to review' AS what, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'links still to review', count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'boats still with 2+ models', count(*) FROM (SELECT from_entity FROM core.relationship WHERE rel_type='instance_of_design'
  AND recorded_to IS NULL AND status <> 'rejected' GROUP BY 1 HAVING count(*) > 1) z;
SELECT e.label AS merged_model, k.label AS into_model FROM core.entity e JOIN core.entity k ON k.entity_id = e.merged_into
 WHERE e.entity_type = 'design' AND e.merged_at > now() - interval '1 minute' ORDER BY 2 LIMIT 20;
$FILE_TAG_66$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0030_family.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_67$
-- Test migration 31 (rolled back)
SELECT status, count(*) FROM ref.design_cluster GROUP BY 1 ORDER BY 1;
SELECT builder||' '||length_ft||CASE WHEN year_min>0 THEN ' ('||year_min||'+)' ELSE '' END AS still_power FROM ref.design_cluster WHERE status='power' ORDER BY 1;
SELECT builder||' '||length_ft AS skipped FROM ref.design_cluster WHERE status='skip' ORDER BY 1;
SELECT c.note AS not_admitted_model, count(*) FROM core.claim c WHERE c.attribute='admission_status' AND c.asserted_by='rule:catalog-excluded' GROUP BY 1 ORDER BY 2 DESC;
$FILE_TAG_67$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0031_restore.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_68$
SELECT 'sabre 34 boats not admitted', count(*) FROM core.claim WHERE attribute='admission_status' AND note='model: Sabre 34';
SELECT builder, length_ft, status FROM ref.design_cluster WHERE builder='Sabre Yachts' AND length_ft=34;
$FILE_TAG_68$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0032_sabre34.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_69$
-- Test migration 33 on the real data (rolled back): Bermuda 40 production, survival buckets, price points
SELECT design, hulls_on_file, first_year, last_year, by_decade FROM gold.design_production WHERE design ILIKE '%bermuda 40%';
SELECT s.survival, count(*) FROM gold.hull_survival s
  JOIN core.relationship r ON r.from_entity = s.hull_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label ILIKE '%bermuda 40%' GROUP BY 1 ORDER BY 2 DESC;
SELECT 'lost without a documented loss' AS check, count(*) FROM gold.hull_survival WHERE survival = 'Lost';
SELECT year, count(*) AS price_points, min(amount), max(amount) FROM gold.price_point GROUP BY 1 ORDER BY 1;
SELECT count(*) AS equipment_makers FROM ref.equipment_maker;
$FILE_TAG_69$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0033_dossier.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_70$
-- Test migration 34 (rolled back): a 3-pack buyer unlocks two boats; the same boat twice costs nothing; card digits refused
INSERT INTO member.customer (customer_id, email, has_account, email_verified) VALUES ('00000000-0000-0000-0000-0000000000a1', 'test@example.com', true, true);
INSERT INTO member.purchase (customer_id, product, amount, status) VALUES ('00000000-0000-0000-0000-0000000000a1', 'dossier_3', 0, 'paid');
INSERT INTO member.entitlement (customer_id, kind, credits, purchase_id)
  SELECT '00000000-0000-0000-0000-0000000000a1', 'dossier_credit', 3, purchase_id FROM member.purchase ORDER BY purchase_id DESC LIMIT 1;
SELECT gold.dossier_completeness('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_pct,
       gold.dossier_completeness((SELECT h.entity_id FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
         ORDER BY gold.dossier_completeness(h.entity_id) LIMIT 1)) AS sparsest_pct;
SELECT member.unlock_dossier('00000000-0000-0000-0000-0000000000a1',
         (SELECT h.entity_id FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
          ORDER BY gold.dossier_completeness(h.entity_id) LIMIT 1)) AS sparse_boat,
       (SELECT credits FROM member.entitlement WHERE kind = 'dossier_credit') AS credits_still;
SELECT member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a') AS unlock_scooch,
       member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a') AS again_free,
       member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '51bbe820-6e43-4f14-8c06-fda2ecb9756d') AS unlock_second;
SELECT kind, credits, hull_id IS NOT NULL AS has_boat FROM member.entitlement ORDER BY entitlement_id;
SELECT product, kind, dossier_credits, owner_access FROM member.product ORDER BY product;
DO $$ BEGIN
  INSERT INTO member.customer (email, display_name) VALUES ('x@example.com', 'card 4111 1111 1111 1111');
  RAISE EXCEPTION 'card digits were NOT refused';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK: card digits refused';
END $$;
-- give-to-get: 1 shared verified report opens all-class figures; 3 earn a free credit; private or unverified reports count for nothing
INSERT INTO member.owned_boat (customer_id, hull_id, verification) VALUES ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'document_checked');
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'private', true),
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'anonymous_benchmarks', false);
SELECT 'after private + unverified' AS step, count(*) FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'anonymous_benchmarks', true);
SELECT 'after 1 shared verified' AS step, string_agg(kind, ', ') FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
UPDATE member.contribution SET verified = true WHERE verified = false;
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'maintenance', 'show_on_dossier', true);
SELECT 'after 3 shared verified' AS step, string_agg(kind || coalesce(' ' || credits, ''), ', ') FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
SELECT member.owner_verified_history('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_badge,
       member.owner_verified_history('51bbe820-6e43-4f14-8c06-fda2ecb9756d') AS other_badge;
$FILE_TAG_70$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0034_membership.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_71$
SELECT count(*) AS years, min(year), max(year) FROM ref.cpi;
SELECT design, decade, price_points, median_ask_nominal, median_ask_today_usd FROM gold.design_price_trend WHERE design ILIKE '%bermuda 40%';
SELECT round(100000 * (SELECT cpi_u FROM ref.cpi WHERE year = 2026) / (SELECT cpi_u FROM ref.cpi WHERE year = 1975)) AS "$100K in 1975 = today";
$FILE_TAG_71$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0035_cpi.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_72$
SELECT d.label AS design, p.label AS designer, r.status FROM core.relationship r JOIN core.entity p ON p.entity_id = r.from_entity
  JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.rel_type = 'designed' AND p.label = 'Bill Tripp Jr.';
SELECT gold.dossier_completeness('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_pct_now;
SELECT count(*) FILTER (WHERE gold.dossier_completeness(r.from_entity) >= 40) AS b40_buyable, count(*) AS b40_hulls
  FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Hinckley Bermuda 40'
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected';
$FILE_TAG_72$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0036_b40_designer.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_73$
SELECT f.label AS from_, r.rel_type, t.label AS to_, r.status FROM core.relationship r
  JOIN core.entity f ON f.entity_id = r.from_entity JOIN core.entity t ON t.entity_id = r.to_entity
 WHERE t.label = 'Block Island 40' ORDER BY 2, 1;
$FILE_TAG_73$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0037_block_island_40.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_74$
-- Round trip on dev (rolled back): undo a slice of BJ's work, replay the export, check it all comes back
CREATE TEMP TABLE replay_file (doc text);
-- 1. wipe the power list and catalog decisions, un-decide 200 curator links
DELETE FROM ref.power_exclusion;
UPDATE ref.design_cluster SET status = 'new', model_name = NULL;
UPDATE core.relationship SET status = 'proposed', decided_by = NULL WHERE rel_id IN
  (SELECT rel_id FROM core.relationship WHERE decided_by LIKE 'curator%' AND recorded_to IS NULL AND status = 'accepted' LIMIT 200);
SELECT (SELECT count(*) FROM ref.power_exclusion) AS power_list, (SELECT count(*) FROM ref.design_cluster WHERE status = 'sail') AS sail_groups,
       (SELECT count(*) FROM core.relationship WHERE recorded_to IS NULL AND status = 'proposed') AS links_waiting;
-- 2. replay
SELECT jsonb_pretty(core.replay_curation(doc::jsonb)) FROM replay_file;
SELECT (SELECT count(*) FROM ref.power_exclusion) AS power_list, (SELECT count(*) FROM ref.design_cluster WHERE status = 'sail') AS sail_groups,
       (SELECT count(*) FROM ref.design_cluster WHERE status = 'power') AS power_groups, (SELECT count(*) FROM ref.design_cluster WHERE status = 'skip') AS skip_groups,
       (SELECT count(*) FROM core.relationship WHERE recorded_to IS NULL AND status = 'proposed') AS links_waiting;
$FILE_TAG_74$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0038_replay.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_75$
SELECT count(*) AS features FROM ref.equipment_feature;
SELECT feature FROM ref.equipment_feature WHERE 'Repowered 2019 with a new Yanmar; Starlink; LiFePO4 bank; new standing rigging 2021; Lewmar electric primary winches; AIS and radar' ~* pattern;
$FILE_TAG_75$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0039_features.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_76$
SELECT count(*) FILTER (WHERE status = 'rejected') AS rejected, count(*) FILTER (WHERE status <> 'rejected') AS kept FROM core.claim WHERE attribute = 'feature' AND value->>'feature' = 'radar' AND recorded_to IS NULL;
$FILE_TAG_76$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/db/tests/test_0040_radar.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_77$
-- Run ONCE in the `postgres` database, as BJ (Entra admin), through the tunnel. Done 2026-11-27. How:
--   infra/envs/prod/with_prod_db.sh bash -c 'psql "$(printf %s "$DATABASE_URL" | sed "s#/nala?#/postgres?#")" -f infra/envs/prod/sql/01_web_role_postgres_db.sql'
-- Creates the PostgreSQL login for the web app's managed identity (no password; it signs in with an Entra token).
SELECT * FROM pgaadauth_create_principal('id-web-nala-prod', false, false);
$FILE_TAG_77$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/infra/envs/prod/sql/01_web_role_postgres_db.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_78$
-- Run in the `nala` database AFTER the migrations (the schemas must exist), and again after any migration adds
-- a schema. Least privilege: the public site reads core/ref/bronze/gold and writes only member.* rows.
--   infra/envs/prod/with_prod_db.sh sh -c 'psql "$DATABASE_URL" -f infra/envs/prod/sql/02_web_grants_nala_db.sql'
GRANT CONNECT ON DATABASE nala TO "id-web-nala-prod";
GRANT USAGE ON SCHEMA core, ref, bronze, gold, member TO "id-web-nala-prod";
GRANT SELECT ON ALL TABLES IN SCHEMA core, ref, bronze, gold TO "id-web-nala-prod";
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA gold TO "id-web-nala-prod";
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA member TO "id-web-nala-prod";
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA member TO "id-web-nala-prod";
-- Tables and views later migrations add get the same rights automatically.
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze, gold GRANT SELECT ON TABLES TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA gold GRANT EXECUTE ON FUNCTIONS TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT SELECT, INSERT, UPDATE ON TABLES TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT USAGE, SELECT ON SEQUENCES TO "id-web-nala-prod";
$FILE_TAG_78$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/infra/envs/prod/sql/02_web_grants_nala_db.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_79$
-- Run ONCE in the `postgres` database, as BJ, through the tunnel (BJ's OK). The weekly dump job's login:
-- it can read every table (pg_read_all_data) and change nothing.
SELECT * FROM pgaadauth_create_principal('id-backup-nala-prod', false, false);
GRANT pg_read_all_data TO "id-backup-nala-prod";
$FILE_TAG_79$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/infra/envs/prod/sql/03_backup_role_postgres_db.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
  BEGIN
    EXECUTE $FILE_TAG_80$
-- Database: postgres

-- DROP DATABASE IF EXISTS postgres;

CREATE DATABASE postgres
    WITH
    OWNER = azure_pg_admin
    ENCODING = 'UTF8'
    LC_COLLATE = 'en_US.utf8'
    LC_CTYPE = 'en_US.utf8'
    LOCALE_PROVIDER = 'libc'
    TABLESPACE = pg_default
    CONNECTION LIMIT = -1
    IS_TEMPLATE = False;

COMMENT ON DATABASE postgres
    IS 'default administrative connection database';
$FILE_TAG_80$;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'EXCEPTION in /Users/bj/nala-project/master_create_of_lod_db.sql: % (SQLSTATE: %)', SQLERRM, SQLSTATE;
  END;
END $OUTER_BATCH$;
