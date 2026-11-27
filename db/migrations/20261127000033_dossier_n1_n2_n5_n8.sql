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
