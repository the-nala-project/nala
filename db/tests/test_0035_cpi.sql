\i migrations/20261127000035_cpi_u.sql
\pset footer off
SELECT count(*) AS years, min(year), max(year) FROM ref.cpi;
SELECT design, decade, price_points, median_ask_nominal, median_ask_today_usd FROM gold.design_price_trend WHERE design ILIKE '%bermuda 40%';
SELECT round(100000 * (SELECT cpi_u FROM ref.cpi WHERE year = 2026) / (SELECT cpi_u FROM ref.cpi WHERE year = 1975)) AS "$100K in 1975 = today";
