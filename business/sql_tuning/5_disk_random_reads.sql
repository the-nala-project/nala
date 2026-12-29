-- DISK query: 20,000 rows at random out of 25 million (larger than memory). Little CPU, nearly all waiting on the disk.
SELECT count(*), sum(b.fixes), max(b.day)
FROM (SELECT (1 + floor(random() * 25000000))::bigint AS id FROM generate_series(1, 20000)) r
JOIN LATERAL (SELECT fixes, day FROM bronze.ais_big WHERE id = r.id OFFSET 0) b ON true;
