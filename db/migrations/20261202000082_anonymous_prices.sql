-- The Nala Project: migration 82 — anonymous price points, and one price per boat (BJ Dec 2).
-- 1. ref.price_observation: an asking price for a class with no boat named (BJ's lists). What is already on file wins: a point is
--    left out when a boat of that class and build year already has an asking price within half a percent.
-- 2. gold.design_price_trend counted listings, so ENCORE, listed by three brokers, was three of the M42's "3 prices". Now each boat
--    counts once a year (her latest asking price), plus the anonymous points. Same columns.
CREATE TABLE IF NOT EXISTS ref.price_observation (
  obs_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  design_id   uuid NOT NULL REFERENCES core.entity(entity_id),
  year_built  int, amount numeric NOT NULL CHECK (amount > 0), currency text NOT NULL DEFAULT 'USD',
  seen_on     date NOT NULL, source text NOT NULL, added_by text NOT NULL, added_at timestamptz NOT NULL DEFAULT now(),
  retired_at  timestamptz,
  UNIQUE (design_id, year_built, amount, seen_on));
GRANT SELECT ON ref.price_observation TO nala_web;

CREATE OR REPLACE VIEW gold.design_price_trend AS
WITH boat AS (   -- one per boat and year: the latest, then the highest of that day
  SELECT DISTINCT ON (p.hull_id, p.year) p.hull_id, p.year, p.amount FROM gold.price_point p
   WHERE p.currency = 'USD' AND p.amount IS NOT NULL ORDER BY p.hull_id, p.year, p.seen_on DESC, p.amount DESC),
pt AS (
  SELECT d.entity_id AS design_id, d.label AS design, b.year, b.amount
    FROM boat b JOIN core.relationship r ON r.from_entity = b.hull_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
    JOIN core.entity d ON d.entity_id = r.to_entity AND d.merged_into IS NULL
  UNION ALL
  SELECT d.entity_id, d.label, extract(year FROM o.seen_on)::int, o.amount
    FROM ref.price_observation o JOIN core.entity d ON d.entity_id = o.design_id AND d.merged_into IS NULL
   WHERE o.currency = 'USD' AND o.retired_at IS NULL)
SELECT pt.design_id, pt.design, (pt.year / 10) * 10 AS decade, count(*) AS price_points,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY pt.amount::double precision))::numeric, 0) AS median_ask_nominal,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY (pt.amount * (SELECT c1.cpi_u FROM ref.cpi c1 ORDER BY c1.year DESC LIMIT 1) / NULLIF(cpi.cpi_u, 0))::double precision))::numeric, 0) AS median_ask_today_usd
  FROM pt LEFT JOIN ref.cpi cpi ON cpi.year = pt.year
 GROUP BY pt.design_id, pt.design, (pt.year / 10) * 10;

-- BJ's Morris list, Dec 2 2026 (class_uploads/morriss_prices.rtf): model, year, price; nothing else taken
INSERT INTO ref.price_observation (design_id, year_built, amount, seen_on, source, added_by)
SELECT DISTINCT d.entity_id, v.y, v.amt, date '2026-12-02', 'BJ''s list of Morris boats for sale, Dec 2 2026', 'curator:bj'
  FROM (VALUES ('Morris Linda', 1987, 69000), ('Morris Leigh 30', 1981, 85000), ('Morris M42', 2007, 555000), ('Morris M36', 2008, 350000), ('Morris M42', 2008, 550000),
               ('Morris 36', 2006, 259000), ('Morris M36', 2005, 273000), ('Morris M36', 2006, 320000), ('Morris M36', 2005, 325000), ('Morris 45 (2000 on)', 2007, 450000),
               ('Morris Frances', 1995, 45000), ('Morris Frances', 1987, 30000), ('Morris Frances 26', 1977, 19900), ('Morris M36', 2005, 189548)) v(cls, y, amt)
  JOIN core.entity d ON d.entity_type = 'design' AND d.label = v.cls AND d.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM gold.price_point p JOIN core.relationship r ON r.from_entity = p.hull_id AND r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design'
                     AND r.recorded_to IS NULL AND r.status <> 'rejected'
                    JOIN core.claim y ON y.entity_id = p.hull_id AND y.attribute = 'year_built' AND y.recorded_to IS NULL AND y.status <> 'rejected' AND y.value_num = v.y
                    WHERE abs(p.amount - v.amt) <= v.amt * 0.005)
ON CONFLICT DO NOTHING;
