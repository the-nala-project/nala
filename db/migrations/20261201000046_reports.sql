-- The Nala Project: migration 46 — foundations for the two report products (BJ Nov 30, 2026; Nala publishes alone for now):
--   * State of the Fleet: a yearly survivor census per class, frozen once published (business/STATE_OF_THE_FLEET.md)
--   * Class Market Report: asking prices, time listed, price cuts per class and period, frozen once published
--     (business/CLASS_MARKET_REPORT.md)
-- Reads only curated facts (status 'accepted') for the census, like the dossiers. Writes no boat data.
-- Numbered 46 (dated 2026-12-01) so it never collides with 45 (photos, branch next/images).

-- 1. Listing sightings: one row per listing per day it was seen, with the price that day. The collector adds a row on
--    every load (weekly scraper, Release 2); the backfill below starts it from the dated price/status facts already on file.
CREATE TABLE bronze.listing_seen (
    listing_id  uuid NOT NULL REFERENCES core.entity(entity_id),
    seen_on     date NOT NULL,
    ask_amount  numeric CHECK (ask_amount IS NULL OR ask_amount > 0),
    currency    text,
    status      text,
    source_id   bigint REFERENCES bronze.source(source_id),
    PRIMARY KEY (listing_id, seen_on)
);
INSERT INTO bronze.listing_seen (listing_id, seen_on, ask_amount, currency, status, source_id)
SELECT c.entity_id, lower(c.valid_period),
       max(CASE WHEN c.attribute = 'ask_price' AND (c.value ->> 'amount') ~ '^[0-9]+(\.[0-9]+)?$'
                THEN (c.value ->> 'amount')::numeric END),
       max(CASE WHEN c.attribute = 'ask_price' THEN c.value ->> 'currency' END),
       max(CASE WHEN c.attribute = 'listing_status' THEN c.value_text END),
       max(c.source_id)
  FROM core.claim c
  JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'listing'
 WHERE c.attribute IN ('ask_price', 'listing_status') AND c.status <> 'rejected' AND lower(c.valid_period) IS NOT NULL
 GROUP BY c.entity_id, lower(c.valid_period)
ON CONFLICT DO NOTHING;

-- 2. Which hulls belong to which class (the same rule as gold.design_production: accepted model link, admitted boats only)
CREATE VIEW gold.class_hull AS
SELECT r.to_entity AS design_id, r.from_entity AS hull_id,
       (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
          AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1) AS year_built
  FROM core.relationship r
  JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.merged_into IS NULL
 WHERE r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                      AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL);

-- 3. Each listing's life: first/last seen, first/last price, price cuts, and whether it is still listed.
--    'gone' = its broker's pages were read again since, more than 14 days later, and it was not there (likely sold).
CREATE VIEW gold.listing_history AS
WITH s AS (
  SELECT listing_id, min(seen_on) AS first_seen, max(seen_on) AS last_seen, count(*) AS sightings,
         (array_agg(ask_amount ORDER BY seen_on)      FILTER (WHERE ask_amount IS NOT NULL))[1] AS first_ask,
         (array_agg(ask_amount ORDER BY seen_on DESC) FILTER (WHERE ask_amount IS NOT NULL))[1] AS last_ask,
         (array_agg(currency   ORDER BY seen_on DESC) FILTER (WHERE currency IS NOT NULL))[1]   AS currency
    FROM bronze.listing_seen GROUP BY listing_id),
cuts AS (
  SELECT listing_id, count(*) FILTER (WHERE ask_amount < prev) AS n_cuts
    FROM (SELECT listing_id, ask_amount, lag(ask_amount) OVER (PARTITION BY listing_id ORDER BY seen_on) AS prev
            FROM bronze.listing_seen WHERE ask_amount IS NOT NULL) z
   GROUP BY listing_id),
broker AS (
  SELECT DISTINCT ON (from_entity) from_entity AS listing_id, to_entity AS broker_id
    FROM core.relationship WHERE rel_type = 'listed_by' AND recorded_to IS NULL AND status <> 'rejected'
   ORDER BY from_entity, rel_id),
broker_last AS (SELECT b.broker_id, max(s.last_seen) AS last_read FROM broker b JOIN s USING (listing_id) GROUP BY b.broker_id),
hull AS (
  SELECT DISTINCT ON (from_entity) from_entity AS listing_id, to_entity AS hull_id
    FROM core.relationship WHERE rel_type = 'listing_of' AND recorded_to IS NULL AND status <> 'rejected'
   ORDER BY from_entity, rel_id)
SELECT s.listing_id, h.hull_id, b.broker_id, s.first_seen, s.last_seen, s.sightings,
       s.first_ask, s.last_ask, s.currency, coalesce(c.n_cuts, 0) AS n_price_cuts,
       (s.last_seen - s.first_seen) AS days_listed,
       CASE WHEN EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = s.listing_id AND x.attribute = 'listing_status'
                           AND x.value_text = 'sold' AND x.recorded_to IS NULL AND x.status <> 'rejected') THEN 'sold'
            WHEN bl.last_read IS NOT NULL AND s.last_seen < bl.last_read - 14 THEN 'gone'
            ELSE 'listed' END AS state
  FROM s
  LEFT JOIN cuts c USING (listing_id)
  LEFT JOIN hull h USING (listing_id)
  LEFT JOIN broker b USING (listing_id)
  LEFT JOIN broker_last bl ON bl.broker_id = b.broker_id;

-- 4. STATE OF THE FLEET -------------------------------------------------------------------------------------------
CREATE TABLE gold.fleet_edition (
    edition_year    int PRIMARY KEY CHECK (edition_year BETWEEN 2000 AND 2100),
    status          text NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
    as_of           date NOT NULL,
    uscg_snapshot   text,           -- the Coast Guard monthly file used, e.g. '2026-12'
    canada_snapshot text,
    headline        text,           -- the curator's one or two sentences for the top of the edition
    published_at    timestamptz,
    published_by    text,
    errata          text            -- dated corrections after publication (the numbers themselves never change)
);
CREATE TABLE gold.fleet_census (
    edition_year      int  NOT NULL REFERENCES gold.fleet_edition ON DELETE CASCADE,
    design_id         uuid NOT NULL,
    design            text NOT NULL,
    first_year        int,
    last_year         int,
    hulls_on_file     int  NOT NULL,
    documented_uscg   int  NOT NULL,   -- latest Coast Guard status = documented
    registered_canada int  NOT NULL,   -- a Transport Canada registration on file
    active            int  NOT NULL,   -- seen in the last 10 years (registry, listing)
    stored            int  NOT NULL,
    dormant           int  NOT NULL,   -- last heard from more than 10 years ago (silence is never loss)
    lost              int  NOT NULL,   -- documented total loss only
    unknown           int  NOT NULL,
    seen_recently_pct int,             -- (active + stored) / hulls on file
    median_age        int,
    by_decade         jsonb,           -- {"1960s": 41, ...} hulls on file by decade built
    PRIMARY KEY (edition_year, design_id)
);

-- the census as it would be published today (the console's preview)
CREATE FUNCTION gold.fleet_census_live() RETURNS TABLE (
    design_id uuid, design text, first_year int, last_year int, hulls_on_file int, documented_uscg int,
    registered_canada int, active int, stored int, dormant int, lost int, unknown int, seen_recently_pct int,
    median_age int, by_decade jsonb)
LANGUAGE sql STABLE AS $$
  WITH us AS (
    SELECT DISTINCT ON (entity_id) entity_id AS hull_id, value_text AS st
      FROM core.claim WHERE attribute = 'uscg_status' AND recorded_to IS NULL AND status = 'accepted'
     ORDER BY entity_id, lower(valid_period) DESC NULLS LAST, claim_id DESC),
  ca AS (
    SELECT DISTINCT entity_id AS hull_id FROM core.claim
     WHERE attribute = 'registration' AND value ->> 'registry' = 'CA-TC' AND recorded_to IS NULL AND status = 'accepted'),
  x AS (
    SELECT ch.design_id, ch.hull_id, ch.year_built, sv.survival, us.st, (ca.hull_id IS NOT NULL) AS canada
      FROM gold.class_hull ch
      LEFT JOIN gold.hull_survival sv ON sv.hull_id = ch.hull_id
      LEFT JOIN us ON us.hull_id = ch.hull_id
      LEFT JOIN ca ON ca.hull_id = ch.hull_id)
  SELECT x.design_id, d.label, min(x.year_built), max(x.year_built), count(*)::int,
         count(*) FILTER (WHERE x.st = 'documented')::int, count(*) FILTER (WHERE x.canada)::int,
         count(*) FILTER (WHERE x.survival = 'Active')::int,  count(*) FILTER (WHERE x.survival = 'Stored')::int,
         count(*) FILTER (WHERE x.survival = 'Dormant')::int, count(*) FILTER (WHERE x.survival = 'Lost')::int,
         count(*) FILTER (WHERE x.survival IS NULL OR x.survival = 'Unknown')::int,
         round(100.0 * count(*) FILTER (WHERE x.survival IN ('Active', 'Stored')) / count(*))::int,
         (extract(year FROM current_date)::int
            - percentile_disc(.5) WITHIN GROUP (ORDER BY x.year_built) FILTER (WHERE x.year_built IS NOT NULL))::int,
         (SELECT jsonb_object_agg(dec, n) FROM (
            SELECT coalesce((y.year_built / 10 * 10)::text || 's', 'unknown') AS dec, count(*) AS n
              FROM gold.class_hull y WHERE y.design_id = x.design_id GROUP BY 1) z)
    FROM x JOIN core.entity d ON d.entity_id = x.design_id
   GROUP BY x.design_id, d.label
$$;

-- publish (freeze) an edition; refuses to overwrite a published one unless p_force (then it is an erratum: say why)
CREATE FUNCTION core.publish_fleet_edition(p_year int, p_by text, p_headline text DEFAULT NULL, p_force boolean DEFAULT false)
RETURNS int LANGUAGE plpgsql AS $$
DECLARE n int;
BEGIN
  IF EXISTS (SELECT 1 FROM gold.fleet_edition WHERE edition_year = p_year AND status = 'published') AND NOT p_force THEN
    RAISE EXCEPTION 'The % edition is already published: its numbers are frozen. Corrections go in errata.', p_year;
  END IF;
  INSERT INTO gold.fleet_edition (edition_year, status, as_of, uscg_snapshot, canada_snapshot, headline, published_at, published_by)
  VALUES (p_year, 'published', current_date,
          (SELECT max(snapshot)::text FROM bronze.uscg_snapshot),
          (SELECT max(snapshot)::text FROM bronze.registry_snapshot WHERE registry = 'CA-TC'),
          p_headline, now(), p_by)
  ON CONFLICT (edition_year) DO UPDATE SET status = 'published', as_of = EXCLUDED.as_of, uscg_snapshot = EXCLUDED.uscg_snapshot,
     canada_snapshot = EXCLUDED.canada_snapshot, headline = coalesce(EXCLUDED.headline, gold.fleet_edition.headline),
     published_at = now(), published_by = p_by;
  DELETE FROM gold.fleet_census WHERE edition_year = p_year;
  INSERT INTO gold.fleet_census SELECT p_year, l.* FROM gold.fleet_census_live() l;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- 5. CLASS MARKET REPORT ------------------------------------------------------------------------------------------
CREATE TABLE gold.market_period (
    period        text PRIMARY KEY CHECK (period ~ '^[0-9]{4}-(Q[1-4]|H[12]|Y)$'),   -- 2026-Q4, 2027-H1, 2027-Y
    as_of         date NOT NULL,
    status        text NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
    published_at  timestamptz,
    published_by  text,
    note          text
);
CREATE TABLE gold.class_market (
    period               text NOT NULL REFERENCES gold.market_period ON DELETE CASCADE,
    design_id            uuid NOT NULL,
    design               text NOT NULL,
    listed_now           int  NOT NULL,
    n_asks               int  NOT NULL,   -- how many asking prices the figures below rest on
    median_ask           numeric,         -- NULL when fewer than 5 prices ("too few to say")
    low_ask              numeric,
    high_ask             numeric,
    median_ask_today_usd numeric,
    gone_last_year       int  NOT NULL,   -- left the market in the 12 months before as_of (sold or withdrawn)
    median_days_listed   int,             -- of those that left (NULL under 5)
    with_price_cut       int  NOT NULL,
    by_decade            jsonb,           -- {"1970s": {"median_today_usd": 210000, "n": 7}, ...} only decades with 5+ prices
    PRIMARY KEY (period, design_id)
);

CREATE FUNCTION gold.class_market_live() RETURNS TABLE (
    design_id uuid, design text, listed_now int, n_asks int, median_ask numeric, low_ask numeric, high_ask numeric,
    median_ask_today_usd numeric, gone_last_year int, median_days_listed int, with_price_cut int, by_decade jsonb)
LANGUAGE sql STABLE AS $$
  WITH lh AS (
    SELECT ch.design_id, l.*
      FROM gold.listing_history l JOIN gold.class_hull ch ON ch.hull_id = l.hull_id
     WHERE coalesce(l.currency, 'USD') = 'USD'),
  now_cpi AS (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1),
  cur AS (
    SELECT lh.design_id, lh.last_ask,
           lh.last_ask * (SELECT cpi_u FROM now_cpi) / nullif((SELECT c.cpi_u FROM ref.cpi c WHERE c.year = extract(year FROM lh.last_seen)::int), 0) AS today
      FROM lh WHERE lh.state = 'listed' AND lh.last_ask IS NOT NULL),
  gone AS (SELECT design_id, days_listed FROM lh WHERE lh.state IN ('gone', 'sold') AND lh.last_seen >= current_date - 365),
  classes AS (SELECT DISTINCT design_id FROM lh)
  SELECT k.design_id, d.label,
         (SELECT count(*) FROM lh WHERE lh.design_id = k.design_id AND lh.state = 'listed')::int,
         (SELECT count(*) FROM cur WHERE cur.design_id = k.design_id)::int,
         (SELECT CASE WHEN count(*) >= 5 THEN round(percentile_cont(.5) WITHIN GROUP (ORDER BY last_ask)::numeric, -3) END FROM cur WHERE cur.design_id = k.design_id),
         (SELECT CASE WHEN count(*) >= 5 THEN min(last_ask) END FROM cur WHERE cur.design_id = k.design_id),
         (SELECT CASE WHEN count(*) >= 5 THEN max(last_ask) END FROM cur WHERE cur.design_id = k.design_id),
         (SELECT CASE WHEN count(*) >= 5 THEN round(percentile_cont(.5) WITHIN GROUP (ORDER BY today)::numeric, -3) END FROM cur WHERE cur.design_id = k.design_id AND today IS NOT NULL),
         (SELECT count(*) FROM gone WHERE gone.design_id = k.design_id)::int,
         (SELECT CASE WHEN count(*) >= 5 THEN percentile_disc(.5) WITHIN GROUP (ORDER BY days_listed) END FROM gone WHERE gone.design_id = k.design_id)::int,
         (SELECT count(*) FROM lh WHERE lh.design_id = k.design_id AND lh.n_price_cuts > 0 AND lh.state = 'listed')::int,
         (SELECT jsonb_object_agg(t.decade::text || 's', jsonb_build_object('median_today_usd', t.median_ask_today_usd, 'n', t.price_points))
            FROM gold.design_price_trend t WHERE t.design_id = k.design_id AND t.price_points >= 5)
    FROM classes k JOIN core.entity d ON d.entity_id = k.design_id
$$;

CREATE FUNCTION core.publish_market_period(p_period text, p_by text, p_force boolean DEFAULT false)
RETURNS int LANGUAGE plpgsql AS $$
DECLARE n int;
BEGIN
  IF EXISTS (SELECT 1 FROM gold.market_period WHERE period = p_period AND status = 'published') AND NOT p_force THEN
    RAISE EXCEPTION 'Market period % is already published: its numbers are frozen.', p_period;
  END IF;
  INSERT INTO gold.market_period (period, as_of, status, published_at, published_by) VALUES (p_period, current_date, 'published', now(), p_by)
  ON CONFLICT (period) DO UPDATE SET status = 'published', as_of = current_date, published_at = now(), published_by = p_by;
  DELETE FROM gold.class_market WHERE period = p_period;
  INSERT INTO gold.class_market SELECT p_period, l.* FROM gold.class_market_live() l;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

-- 6. Only the curator publishes: the public site's login may read the reports, never run the publish functions
REVOKE ALL ON FUNCTION core.publish_fleet_edition(int, text, text, boolean) FROM PUBLIC;
REVOKE ALL ON FUNCTION core.publish_market_period(text, text, boolean) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    REVOKE ALL ON FUNCTION core.publish_fleet_edition(int, text, text, boolean) FROM nala_web;
    REVOKE ALL ON FUNCTION core.publish_market_period(text, text, boolean) FROM nala_web;
    GRANT SELECT ON gold.fleet_edition, gold.fleet_census, gold.market_period, gold.class_market,
                    gold.class_hull, gold.listing_history, bronze.listing_seen TO nala_web;
  END IF;
END $$;

-- 7. The paid report as a product: hidden (active = false) until BJ sets a price and creates it in Stripe
INSERT INTO member.product (product, title, kind, dossier_credits, owner_access, active, note)
VALUES ('class_market_report', 'Class Market Report (one class, one period)', 'one_time', 0, false, false,
        'BJ Nov 30: price to decide (~$39-79); activate when the Stripe price exists')
ON CONFLICT (product) DO NOTHING;
