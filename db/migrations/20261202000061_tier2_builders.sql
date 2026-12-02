-- The Nala Project: migration 61 — Spirit Yachts all in (decision 75) and the Tier 2 builders (BJ Nov 27, 2026).
-- Spirit Yachts: every model, exempt from the size rule like Morris, Shannon and Hinckley ("spirit will be yes ... all included").
-- Tier 2 (35 ft rule applies): Hallberg-Rassy (Sweden), Baltic Yachts (Finland), Rustler Yachts (UK), Leonardo Yachts (Italy,
-- the Eagle motor launches: power). Confirmed aliases only where they cannot catch other boats: plain "Baltic", "Eagle" and
-- "Spirit" would (Baltic 38 by other yards, every boat named Eagle or Free Spirit); "HR" stays proposed for BJ.
-- No re-load now: the next regular USCG / Canada / broker loads pick them up, and new catalog groups come to the Catalog tab.
UPDATE ref.builder_min_loa SET min_loa_ft = 0, note = 'decision 75: every Spirit Yachts model, exempt from the size rule (BJ Nov 27)'
 WHERE builder = 'Spirit Yachts';

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', b, 'migration:61' FROM unnest(ARRAY['Hallberg-Rassy', 'Baltic Yachts', 'Rustler Yachts', 'Leonardo Yachts']) b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = b AND merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a.alias, ARRAY[a.canon], 'confirmed', 'Tier 2 builder (BJ Nov 27; migration 61)', current_date, 'BJ', current_date
  FROM (VALUES ('Hallberg-Rassy', 'Hallberg-Rassy'), ('Hallberg Rassy', 'Hallberg-Rassy'), ('HallbergRassy', 'Hallberg-Rassy'),
               ('Hallberg-Rassys Varvs AB', 'Hallberg-Rassy'), ('Baltic Yachts', 'Baltic Yachts'), ('Baltic Yachts Oy', 'Baltic Yachts'),
               ('Rustler Yachts', 'Rustler Yachts'), ('Rustler', 'Rustler Yachts'), ('Leonardo Yachts', 'Leonardo Yachts'),
               ('Leonardo Eagle', 'Leonardo Yachts')) a(alias, canon)
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a.alias);
INSERT INTO ref.name_alias (kind, alias, canonical, status, note)
SELECT 'builder', 'HR', ARRAY['Hallberg-Rassy'], 'proposed', 'BJ to confirm: short, may catch other text'
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = 'HR');

-- the Eagle launches are power boats
INSERT INTO ref.power_builder (spelling, note) VALUES ('Leonardo Yachts', 'Eagle motor launches (Tier 2, BJ Nov 27)'), ('Leonardo Eagle', 'Eagle motor launches')
ON CONFLICT (spelling) DO NOTHING;

-- groups the size rule had skipped automatically that Spirit's new floor admits come back as new
UPDATE ref.design_cluster SET status = 'new', decided_by = NULL, decided_at = NULL
 WHERE status = 'skip' AND decided_by = 'rule:size' AND ref.size_admitted(builder, model_name, median_len);
