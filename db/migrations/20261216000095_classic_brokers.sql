-- Four brokers of one-off and classic yachts (BJ Dec 16 2026): Sandeman, Brooklin, Artisan, Concordia. Ids are in code/scrapers.txt.
-- Put in PAUSED: nothing is fetched until the curator turns one on in the console (Admin tab). Brooklin and Concordia are asked first.
INSERT INTO ref.scrape_schedule (scraper, every_days, next_run, paused, changed_by)
SELECT s, 7, (date_trunc('week', now() AT TIME ZONE 'UTC') + interval '7 days 6 hours') AT TIME ZONE 'UTC', true, 'migration:95'
  FROM unnest(ARRAY['broker-sandeman', 'broker-brooklin', 'broker-artisan', 'broker-concordia']) s
ON CONFLICT DO NOTHING;
-- The Concordia builder, as the brokers and the Coast Guard write the name (BJ Dec 16: "concordias designer builder class")
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, confirmed_by, confirmed_on) VALUES
  ('builder', 'Abeking & Rasmussen', '{Abeking & Rasmussen}', 'confirmed', 'Lemwerder, Germany; built 99 of the 103 Concordia yawls', 'Bernard', DATE '2026-12-16'),
  ('builder', 'Abeking and Rasmussen', '{Abeking & Rasmussen}', 'confirmed', 'same yard, "and" for "&"', 'Bernard', DATE '2026-12-16')
ON CONFLICT (kind, alias) DO NOTHING;
