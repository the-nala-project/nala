-- The Nala Project: migration 67 — systems and block upgrades ("the B-52 idea", BJ Dec 2 2026: classic yachts are B-52
-- airframes: the hull flies on while engines and avionics are refit in blocks). Per hull, a "last refreshed" year for each
-- system: propulsion, electronics, electrical, comfort, rig and sails, hull. Evidence, each kept with its words and source:
--   era     ref.tech_era: gear a listing names that was only sold from a known year (Raymarine Axiom => electronics 2017 or later)
--   stated  a year a listing states next to a refit word ("new 2019 Spectra watermaker", "engine rebuilt 2018")
--   engine  the engine records' year (an engine newer than the hull = a repower)
-- The first two are 'system_refresh' claims proposed by the collector ("collector systems"); the engine evidence is read from
-- the engine records here. Listing diffs (in the 2021 listing, not the 2016 one) come later.
-- BJ edits ref.tech_era and ref.hull_system like the features table. Years in ref.tech_era are first-sold years (Claude's
-- curation, Dec 2 2026): a check by BJ is welcome.

CREATE TABLE ref.hull_system (
    system    text PRIMARY KEY,
    label     text NOT NULL,
    sort      int NOT NULL,
    words     text NOT NULL,      -- regex (case-insensitive): words that tie a stated year to this system
    note      text
);
INSERT INTO ref.hull_system (system, label, sort, words, note) VALUES
  ('propulsion',  'Propulsion',  10, '\m(engine|repower(ed)?|diesel|transmission|gear ?box|sail ?drive|shaft|propeller|prop|cutless|cutlass|stuffing box|dripless|exhaust|injectors?|turbo|heat exchanger|raw water pump|water pump|engine mounts|outdrive|ips|pod drives?)\M', 'engine, gearbox and running gear'),
  ('electronics', 'Electronics', 20, '\m(chart ?plotter|plotter|radar|auto ?pilot|instruments?|electronics|ais|vhf|gps|mfd|multi-?function display|sonar|depth ?sounder|fish ?finder|wind instruments?|starlink|nav(igation)? (system|package|suite))\M', 'navigation and communications ("avionics")'),
  ('electrical',  'Electrical',  30, '\m(batter(y|ies)|alternator|battery charger|charger|inverter|solar( panels?)?|wiring|rewired|re-?wire|electrical( panel| system)?|shore power|lithium|lifepo4|wind generator|regulator|distribution panel)\M', 'batteries, charging and wiring'),
  ('comfort',     'Comfort',     40, '\m(water ?maker|generator|genset|air ?condition(ing|er)?|a/c|heater|heating|refrigerat(ion|or)|fridge|freezer|holding tank|waste (system|hoses)|sanitation|plumbing|hoses|heads?|toilet|water heater|stove|galley|stereo|speakers|entertainment system|upholstery|cushions|canvas|bimini|dodger|interior)\M', 'watermaker, genset, air conditioning, galley, heads, canvas'),
  ('rig',         'Rig and sails', 50, '\m(standing rigging|running rigging|rigging|rigged|mast|boom|sails?|mainsail|main|genoa|jib|headsail|furler|furling|halyards?|spreaders?|chain ?plates|spinnaker|code zero|winch(es)?)\M', 'mast, rigging, sails and furlers'),
  ('hull',        'Hull',        60, '\m(barrier coat|hull paint(ed)?|awl ?grip(ped)?|topsides|gel ?coat|recore[d]?|re-?cored|blisters?|osmosis|keel bolts|keel|teak decks?|deck|rudder|through-?hulls|thru-?hulls|seacocks|bottom (job|stripped|peeled))\M', 'structure, decks and finish (bottom paint alone is routine, not a refit)');

CREATE TABLE ref.tech_era (
    era_id     int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    system     text NOT NULL REFERENCES ref.hull_system,
    label      text NOT NULL,      -- as shown: "Raymarine Axiom displays"
    pattern    text NOT NULL,      -- regex, case-insensitive, on the listing's readable text
    year_from  int NOT NULL,       -- first year it was sold: fitted this year or later
    year_to    int,                -- last year sold, if known (not used for dating yet)
    note       text,
    UNIQUE (system, label)
);
INSERT INTO ref.tech_era (system, label, pattern, year_from, note) VALUES
  -- electronics
  ('electronics', 'Raymarine Axiom displays',          '\maxiom\M', 2017, NULL),
  ('electronics', 'Raymarine Element displays',        '\mraymarine element\M|\melement (7|9|12) ?hv\M', 2019, NULL),
  ('electronics', 'Raymarine eS series displays',      '\mraymarine es ?(7|9|12)\d?\M|\mes(78|97|98|127|128) ?\M', 2013, NULL),
  ('electronics', 'Raymarine new e-Series (e7 to e165)', '\mraymarine (e7|e95|e97|e125|e127|e165)\M|\m(e95|e97|e125|e127|e165)\M', 2010, NULL),
  ('electronics', 'Raymarine Quantum radar',           '\mquantum (2 )?(doppler )?radar\M|\mraymarine quantum\M', 2016, NULL),
  ('electronics', 'Raymarine Evolution autopilot',     '\mev-(1|100|200|400)\M|\mevolution (autopilot|pilot)\M', 2013, NULL),
  ('electronics', 'Garmin GPSMAP 8400/8600 series',    '\mgpsmap ?8[46]\d\d', 2016, NULL),
  ('electronics', 'Garmin GPSMAP 7400/7600 series',    '\mgpsmap ?7[46]\d\d', 2016, NULL),
  ('electronics', 'Garmin GPSMAP 740/741 series',      '\mgpsmap ?74[01]', 2013, NULL),
  ('electronics', 'Garmin GPSMAP 8000 glass helm',     '\mgpsmap ?80\d\d', 2013, NULL),
  ('electronics', 'Garmin GPSMAP 4000/5000 series',    '\mgpsmap ?[45]2\d\d', 2008, NULL),
  ('electronics', 'Garmin Fantom radar',               '\mfantom\M', 2017, NULL),
  ('electronics', 'Garmin Reactor autopilot',          '\mreactor (40 )?(autopilot|pilot|hydraulic|corepack)\M|\mgarmin reactor\M', 2016, NULL),
  ('electronics', 'B&G Zeus3 / Zeus S',                '\mzeus ?(3|³|s)\M', 2018, NULL),
  ('electronics', 'B&G Zeus2',                         '\mzeus ?2\M', 2014, NULL),
  ('electronics', 'B&G Vulcan',                        '\mvulcan (5|7|9|12)\M|\mb&g vulcan\M', 2015, NULL),
  ('electronics', 'B&G H5000',                         '\mh5000\M', 2014, NULL),
  ('electronics', 'Simrad NSS evo3 / NSO evo3 / NSX',  '\m(nss|nso) ?evo ?3\M|\msimrad nsx\M', 2017, NULL),
  ('electronics', 'Simrad NSS evo2',                   '\mnss ?evo ?2\M', 2014, NULL),
  ('electronics', 'Simrad HALO radar',                 '\mhalo ?(20\+?|24|3|4|6|\d{2,})?\s*(pulse compression |open array )?radar\M|\msimrad halo\M', 2015, NULL),
  ('electronics', 'Broadband radar (BR24 / 3G / 4G)',  '\mbroadband (3g |4g )?radar\M|\mbr24\M', 2009, NULL),
  ('electronics', 'Lowrance HDS Live',                 '\mhds[- ]?live\M', 2018, NULL),
  ('electronics', 'Furuno TZtouch3',                   '\mtz ?touch ?3\M', 2019, NULL),
  ('electronics', 'Furuno TZtouch2',                   '\mtz ?touch ?2\M', 2015, NULL),
  ('electronics', 'Furuno TZtouch',                    '\mtz ?touch\M', 2012, NULL),
  ('electronics', 'Furuno NavNet 3D',                  '\mnavnet ?3d\M', 2007, NULL),
  ('electronics', 'Furuno DRS-NXT Doppler radar',      '\mdrs\d+d?[- ]?nxt\M', 2017, NULL),
  ('electronics', 'AIS transponder (Class B)',         '\mais (class b )?transponder\M|\mclass b ais\M|\mais transceiver\M', 2008, 'US Class B approval 2008; most fitted 2010 on'),
  ('electronics', 'AIS receiver',                      '\mais receiver\M', 2004, NULL),
  ('electronics', 'Starlink',                          '\mstarlink\M', 2022, 'maritime/RV service from 2022'),
  ('electronics', 'Iridium GO!',                       '\miridium go\M', 2014, NULL),
  ('electronics', 'NMEA 2000 network',                 '\mnmea ?2000\M|\mn2k\M', 2002, NULL),
  -- electrical
  ('electrical',  'Lithium (LiFePO4) house bank',      '\m(lithium|lifepo4|lifepo|li-ion)\M', 2015, 'BJ: LiFePO4 => 2015+'),
  ('electrical',  'Battle Born lithium batteries',     '\mbattle ?born\M', 2016, NULL),
  ('electrical',  'Victron Cerbo GX',                  '\mcerbo\M', 2020, NULL),
  ('electrical',  'Victron MultiPlus-II',              '\mmultiplus[- ]?ii\M|\mmulti ?plus 2\M', 2018, NULL),
  ('electrical',  'Victron SmartSolar charge controller', '\msmart ?solar\M', 2017, NULL),
  ('electrical',  'Firefly carbon-foam batteries',     '\mfirefly (oasis|carbon|batter)', 2013, NULL),
  -- propulsion
  ('propulsion',  'Yanmar 4JH45/57/80/110',            '\m[34]jh(45|57|80|110)\M', 2016, NULL),
  ('propulsion',  'Yanmar 3JH5E / 4JH5E',              '\m[34]jh5', 2013, NULL),
  ('propulsion',  'Yanmar 3JH4E / 4JH4',               '\m[34]jh4', 2005, NULL),
  ('propulsion',  'Yanmar 2YM / 3YM',                  '\m[23]ym ?(15|20|30)?\M', 2004, NULL),
  ('propulsion',  'Yanmar 4JH3',                       '\m4jh3', 1999, NULL),
  ('propulsion',  'Yanmar 4JH2 / 3JH2',                '\m[34]jh2', 1990, NULL),
  ('propulsion',  'Beta Marine diesel',                '\mbeta (marine )?(1[04]|16|20|25|28|30|35|38|43|50|60|75|85|90|105)\M', 1990, NULL),
  ('propulsion',  'Volvo Penta D1/D2 series',          '\md[12][- ]\d{2}\M', 2005, NULL),
  ('propulsion',  'Volvo Penta D3/D4/D6',              '\md[346][- ]\d{3}\M', 2003, NULL),
  ('propulsion',  'Volvo Penta IPS pod drives',        '\mips ?\d{3}\M|\mvolvo (penta )?ips\M', 2005, NULL),
  ('propulsion',  'Cummins QSB/QSC/QSM common-rail',   '\mqs[bcm] ?\d', 2001, NULL),
  ('propulsion',  'Caterpillar C7/C9 ACERT',           '\mc(7|9)(\.1)? ?(acert)?\M.{0,20}(cat|caterpillar|hp|diesel)|\m(cat|caterpillar) c(7|9)', 2004, NULL),
  ('propulsion',  'Torqeedo electric drive',           '\mtorqeedo\M', 2006, NULL),
  -- rig and sails
  ('rig',         'North Sails 3Di',                   '\m3di\M', 2009, NULL),
  ('rig',         'North Sails NPL Tour',              '\mnpl( tour)?\M', 2017, NULL),
  ('rig',         'Dyneema (DUX) standing rigging',    '\mdux\M|\mdyneema (standing )?rigging\M', 2009, NULL);

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('system_refresh', '{hull}', 'json', NULL, true,
   '{"system", "year", "basis": "era|stated", "detail", "mention"}: a system refit dated by a listing (migration 67, collector systems)')
ON CONFLICT (attribute) DO NOTHING;

-- All dated evidence for one hull, newest first per system. kind: 'refit' (dated after the hull was built), 'original'
-- (could be as built), 'or_later' (tech era: fitted that year or later)
CREATE FUNCTION gold.hull_system_evidence(p_hull uuid)
RETURNS TABLE (system text, label text, sort int, year int, basis text, kind text, detail text, mention text, status text,
               url text, seen_on date, first_sold int)
LANGUAGE sql STABLE AS $$
  WITH built AS (
    SELECT (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = p_hull AND c.attribute = 'year_built'
             AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) AS y),
  ev AS (
    SELECT c.value->>'system' AS system, (c.value->>'year')::int AS year, c.value->>'basis' AS basis, c.value->>'detail' AS detail,
           c.value->>'mention' AS mention, c.status, s.url, lower(c.valid_period) AS seen_on
      FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
     WHERE c.entity_id = p_hull AND c.attribute = 'system_refresh' AND c.recorded_to IS NULL AND c.status <> 'rejected'
    UNION ALL
    -- the engines fitted now: their year (from the engine records) dates the propulsion block
    SELECT 'propulsion', y.value_num::int, 'engine',
           nullif(trim(coalesce(mk.value #>> '{}', '') || ' ' || coalesce(md.value #>> '{}', '')), ''),
           'engine year ' || y.value_num::int, y.status, s.url, lower(y.valid_period)
      FROM core.relationship r
      JOIN core.claim y ON y.entity_id = r.from_entity AND y.attribute = 'engine_year' AND y.recorded_to IS NULL AND y.status <> 'rejected'
      LEFT JOIN LATERAL (SELECT value FROM core.claim WHERE entity_id = r.from_entity AND attribute = 'engine_make' AND recorded_to IS NULL
                          AND status <> 'rejected' ORDER BY status = 'accepted' DESC LIMIT 1) mk ON true
      LEFT JOIN LATERAL (SELECT value FROM core.claim WHERE entity_id = r.from_entity AND attribute = 'engine_model' AND recorded_to IS NULL
                          AND status <> 'rejected' ORDER BY status = 'accepted' DESC LIMIT 1) md ON true
      LEFT JOIN bronze.source s ON s.source_id = y.source_id
     WHERE r.to_entity = p_hull AND r.rel_type = 'engine_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
       AND (r.valid_period IS NULL OR upper_inf(r.valid_period)) AND y.value_num BETWEEN 1900 AND 2100)
  SELECT ev.system, hs.label, hs.sort,
         CASE WHEN ev.basis = 'era' THEN greatest(ev.year, built.y) ELSE ev.year END,
         ev.basis,
         CASE WHEN ev.basis = 'era' AND (built.y IS NULL OR ev.year > built.y + 1) THEN 'or_later'
              WHEN built.y IS NOT NULL AND ev.year <= built.y + 1 THEN 'original'
              ELSE 'refit' END,
         ev.detail, ev.mention, ev.status, ev.url, ev.seen_on, CASE WHEN ev.basis = 'era' THEN ev.year END
    FROM ev JOIN ref.hull_system hs ON hs.system = ev.system CROSS JOIN built
   ORDER BY hs.sort, 4 DESC, ev.basis = 'stated' DESC, ev.seen_on DESC NULLS LAST
$$;

-- The latest dated block per system (one row per system that has evidence)
CREATE FUNCTION gold.hull_systems(p_hull uuid)
RETURNS TABLE (system text, label text, sort int, year int, basis text, kind text, evidence int)
LANGUAGE sql STABLE AS $$
  SELECT DISTINCT ON (e.sort) e.system, e.label, e.sort, e.year, e.basis, e.kind, count(*) OVER (PARTITION BY e.system)::int
    FROM gold.hull_system_evidence(p_hull) e
   ORDER BY e.sort, e.year DESC, e.basis = 'stated' DESC
$$;

-- Per class: for each system, how many hulls have their latest dated block in each period (only hulls with a refit or
-- tech-era date count; 'original' evidence is not a block refit)
CREATE FUNCTION gold.class_system_blocks(p_design uuid)
RETURNS TABLE (system text, label text, sort int, block text, hulls int)
LANGUAGE sql STABLE AS $$
  WITH h AS (
    SELECT r.from_entity AS id FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
     WHERE r.to_entity = p_design AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'),
  s AS (
    SELECT x.* FROM h CROSS JOIN LATERAL gold.hull_systems(h.id) x WHERE x.kind <> 'original')
  SELECT s.system, s.label, s.sort,
         CASE WHEN s.year < 2000 THEN 'before 2000' WHEN s.year < 2010 THEN '2000s' WHEN s.year < 2020 THEN '2010s' ELSE '2020s' END,
         count(*)::int
    FROM s GROUP BY 1, 2, 3, 4 ORDER BY 3, 4
$$;

-- the dossier's "Refit and yard history" section counts as filled once any system block is dated
CREATE OR REPLACE FUNCTION gold.dossier_sections(p_hull uuid) RETURNS TABLE (section text, filled boolean) LANGUAGE sql STABLE AS $$
  WITH c AS (SELECT attribute FROM core.claim WHERE entity_id = p_hull AND recorded_to IS NULL AND status IN ('accepted','proposed','disputed')),
       d AS (SELECT to_entity AS id FROM core.relationship WHERE from_entity = p_hull AND rel_type = 'instance_of_design'
               AND recorded_to IS NULL AND status <> 'rejected'),
       who AS (SELECT r.from_entity AS id FROM core.relationship r JOIN d ON r.to_entity = d.id
               WHERE r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status <> 'rejected')
  SELECT * FROM (VALUES
    ('Images', EXISTS (SELECT 1 FROM bronze.image i WHERE i.status = 'accepted'
                        AND (i.design_id IN (SELECT id FROM d) OR i.party_id IN (SELECT id FROM who)))),
    ('Lineage', EXISTS (SELECT 1 FROM who) OR EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = p_hull
                        AND rel_type = 'hull_built_by' AND recorded_to IS NULL AND status <> 'rejected')),
    ('Specifications', (SELECT count(DISTINCT attribute) FROM c WHERE attribute IN ('year_built','loa_ft','lwl_ft','beam_ft',
                        'draft_max_ft','displacement_lb','ballast_lb','sail_area_sqft','hull_material')) >= 5),
    ('Survival status', coalesce((SELECT survival <> 'Unknown' FROM gold.hull_survival WHERE hull_id = p_hull), false)),
    ('Registry record', EXISTS (SELECT 1 FROM c WHERE attribute IN ('uscg_status','registration','hailing_port'))),
    ('Sister ships', (SELECT count(*) FROM core.relationship r JOIN d ON r.to_entity = d.id WHERE r.rel_type = 'instance_of_design'
                        AND r.recorded_to IS NULL AND r.status <> 'rejected') > 1),
    ('Price history', EXISTS (SELECT 1 FROM gold.price_point WHERE hull_id = p_hull)),
    ('Equipment', EXISTS (SELECT 1 FROM c WHERE attribute = 'gear')),
    ('Hull number / HIN', EXISTS (SELECT 1 FROM c WHERE attribute IN ('hull_no','hin'))),
    ('Races and regattas', false),
    ('Ownership turnover', false),
    ('Refit and yard history', EXISTS (SELECT 1 FROM gold.hull_systems(p_hull) WHERE kind <> 'original'))
  ) AS t(section, filled)
$$;
