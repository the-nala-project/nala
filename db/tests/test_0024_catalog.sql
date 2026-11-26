-- Test migration 24 + the catalog cluster query (rolled back by run_one.sh)
\i migrations/20261126000024_design_catalog.sql
\pset footer off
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
