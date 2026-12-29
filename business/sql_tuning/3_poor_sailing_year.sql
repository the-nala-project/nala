-- POOR version of GOOD 1: same rows, written badly on purpose
SELECT DISTINCT v.mmsi, v.vessel_name, v.length_m,
  (SELECT count(*)   FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS days,      -- cast on the column: index unusable
  (SELECT sum(fixes) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS fixes,     -- the same scan again
  (SELECT max(p.last_at) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS last_at,
  (SELECT p.last_lat FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lat,
  (SELECT p.last_lon FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lon
FROM bronze.ais_vessel v
WHERE v.vessel_type::text = '36' AND v.length_m BETWEEN 18 AND 18.4                                  -- every vessel scanned 5 times, then 10 kept
ORDER BY days DESC, v.mmsi
LIMIT 10;
