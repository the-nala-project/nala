-- The Nala Project: migration 66 — Cape Dory Yachts (sail AND power) and Robinhood Marine (BJ Dec 2 2026: "add cape dory both
-- power and sail"; "some Cape Dory sailboat molds went to Robinhood Marine who build them one off: Robinhood Marine too is a
-- builder"). Cape Dory, Massachusetts 1963-c.1992 (Andrew Vavolotis; Carl Alberg sail designs; trawlers from the 1984 Cape
-- Dory 28 Flybridge). Robinhood Marine, Georgetown, Maine: Cape Dory's sail molds after it closed. Both yards admit boats from
-- 25 ft (the Cape Dory 25 to 45 and the trawlers; the small daysailers stay out). Confirmed spellings so the registries find
-- their boats. The molds story is in data/builder_lineage.csv (infra/envs/live/load_refs.sh).

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', b, 'migration:66' FROM unnest(ARRAY['Cape Dory Yachts', 'Robinhood Marine']) b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = b AND merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a.alias, ARRAY[a.canon], 'confirmed', 'BJ Dec 2 2026 (migration 66)', current_date, 'BJ', current_date
  FROM (VALUES ('Cape Dory Yachts', 'Cape Dory Yachts'), ('Cape Dory', 'Cape Dory Yachts'), ('Cape Dory Yacht', 'Cape Dory Yachts'),
               ('Cape Dory Yachts Inc', 'Cape Dory Yachts'), ('Cape Dory Marine', 'Cape Dory Yachts'), ('CapeDory', 'Cape Dory Yachts'),
               ('Robinhood Marine', 'Robinhood Marine'), ('Robinhood Marine Center', 'Robinhood Marine'), ('Robin Hood Marine', 'Robinhood Marine'),
               ('Robinhood', 'Robinhood Marine')) a(alias, canon)
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a.alias);

INSERT INTO ref.builder_min_loa (builder, pattern, min_loa_ft, note)
VALUES ('Cape Dory Yachts', 'cape\s*dory', 25, 'BJ Dec 2 2026: sail and power from 25 ft (migration 66)'),
       ('Robinhood Marine', 'robin\s*hood', 25, 'BJ Dec 2 2026: Cape Dory molds, built semi-custom (migration 66)')
ON CONFLICT (builder) DO NOTHING;
