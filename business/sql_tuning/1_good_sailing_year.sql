-- GOOD 1: the 10 sailing vessels of 18 to 18.4 m seen on the most days, with their latest position
SELECT v.mmsi, v.vessel_name, v.length_m, p.days, p.fixes, l.last_at, l.last_lat, l.last_lon
FROM bronze.ais_vessel v
JOIN LATERAL (SELECT count(*) AS days, sum(fixes) AS fixes
              FROM bronze.ais_position WHERE mmsi = v.mmsi) p ON true          -- primary key (mmsi, day)
JOIN LATERAL (SELECT last_at, last_lat, last_lon
              FROM bronze.ais_position WHERE mmsi = v.mmsi ORDER BY day DESC LIMIT 1) l ON true
WHERE v.vessel_type = 36 AND v.length_m BETWEEN 18 AND 18.4
ORDER BY p.days DESC, v.mmsi
LIMIT 10;
