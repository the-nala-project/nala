-- The Nala Project: migration 56 — restoration cost estimate and valuation (RESTORATION_COST_MODEL.md).
-- Bottom-up: hours x regional yard rate + materials, scaled by length; blended later with anonymous owner observations.
-- The seeded hours, materials and rates are DRAFT STARTING ASSUMPTIONS (Claude, Dec 2 2026) for a 40 ft fiberglass boat,
-- verified = false: the public estimate shows only verified rows; staging (NALA_ESTIMATOR=1) shows the drafts so BJ can
-- check them against published yard rates and trade figures and flip verified, with a source, row by row.
CREATE TABLE ref.restoration_job (
    job        text PRIMARY KEY,
    label      text NOT NULL,
    grade      text NOT NULL CHECK (grade IN ('sailing', 'sympathetic', 'concours')),  -- the lowest target grade that includes it
    hours_low  numeric NOT NULL, hours_typ numeric NOT NULL, hours_high numeric NOT NULL,   -- yard hours on a 40 ft boat
    mat_low    numeric NOT NULL, mat_typ   numeric NOT NULL, mat_high   numeric NOT NULL,   -- materials and outside services, USD
    size_exp   numeric NOT NULL DEFAULT 2,     -- cost scales with (LOA / 40) ^ size_exp (2 = surface area)
    source     text NOT NULL,
    verified   boolean NOT NULL DEFAULT false
);
CREATE TABLE ref.yard_labor_rate (
    region   text PRIMARY KEY,
    rate_low numeric NOT NULL, rate_high numeric NOT NULL,   -- USD per yard hour
    year     int NOT NULL,
    source   text NOT NULL,
    verified boolean NOT NULL DEFAULT false
);
-- anonymous owner observations: never shown one by one; only cells with 5 or more appear (gold.restoration_cost_cell)
CREATE TABLE member.cost_observation (
    observation_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id uuid REFERENCES member.customer(customer_id),
    design_id   uuid REFERENCES core.entity(entity_id),
    job         text NOT NULL REFERENCES ref.restoration_job(job),
    year_done   int NOT NULL CHECK (year_done BETWEEN 1950 AND 2100),
    region      text,
    amount      numeric NOT NULL CHECK (amount > 0 AND amount < 5000000),
    label       text NOT NULL DEFAULT 'owner-reported' CHECK (label IN ('owner-reported', 'owner-verified', 'broker-claimed', 'published', 'surveyor', 'yard-range')),
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE VIEW gold.restoration_cost_cell AS
SELECT design_id, job, count(*) AS n,
       percentile_cont(.25) WITHIN GROUP (ORDER BY amount * (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1) / NULLIF(c.cpi_u, 0)) AS p25_today,
       percentile_cont(.75) WITHIN GROUP (ORDER BY amount * (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1) / NULLIF(c.cpi_u, 0)) AS p75_today
  FROM member.cost_observation o LEFT JOIN ref.cpi c ON c.year = o.year_done
 GROUP BY design_id, job HAVING count(*) >= 5;

INSERT INTO ref.restoration_job (job, label, grade, hours_low, hours_typ, hours_high, mat_low, mat_typ, mat_high, size_exp, source) VALUES
 ('survey',     'Pre-purchase survey and haul-out',           'sailing',      0,   0,   0,   900,  1300,  2000, 1, 'draft assumption'),
 ('keelbolts',  'Keel bolts: inspect, draw, replace',          'sailing',     20,  40,  80,  1000,  2000,  4000, 1, 'draft assumption'),
 ('chainplates','Chainplates: pull, inspect, replace',         'sailing',     30,  50,  90,  1500,  2500,  4000, 1, 'draft assumption'),
 ('rigging',    'Standing rigging replacement',                'sailing',     30,  40,  60,  6000,  9000, 12000, 1, 'draft assumption'),
 ('bottom',     'Bottom: strip, barrier coat, paint',          'sympathetic', 40,  60,  90,  2000,  3000,  4500, 2, 'draft assumption'),
 ('deckcore',   'Deck core repair (wet core)',                 'sympathetic', 60, 150, 400,  2000,  5000, 10000, 2, 'draft assumption'),
 ('repower',    'Re-power: new diesel, mounts, shaft',         'sympathetic', 60,  90, 140, 18000, 24000, 32000, 1, 'draft assumption'),
 ('electrical', 'Electrical rewire and panel',                 'sympathetic', 80, 140, 220,  4000,  7000, 12000, 1, 'draft assumption'),
 ('plumbing',   'Plumbing, tanks and head',                    'sympathetic', 40,  70, 120,  2500,  4000,  7000, 1, 'draft assumption'),
 ('sails',      'New working sails (main and jib)',            'sympathetic',  0,   0,   0,  9000, 12000, 18000, 2, 'draft assumption'),
 ('varnish',    'Brightwork: strip and varnish',               'sympathetic', 60, 120, 200,   800,  1500,  2500, 2, 'draft assumption'),
 ('awlgrip',    'Topsides: fair and Awlgrip',                  'concours',   120, 180, 260,  5000,  8000, 12000, 2, 'draft assumption'),
 ('teakdeck',   'Teak deck replacement',                       'concours',   400, 600, 900, 15000, 25000, 35000, 2, 'draft assumption'),
 ('interior',   'Interior refinish and upholstery',            'concours',   100, 200, 400,  2000,  5000,  9000, 2, 'draft assumption');
INSERT INTO ref.yard_labor_rate (region, rate_low, rate_high, year, source) VALUES
 ('Maine',        95, 115, 2026, 'draft assumption'),
 ('Rhode Island',110, 135, 2026, 'draft assumption'),
 ('Florida',     100, 125, 2026, 'draft assumption');

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON ref.restoration_job, ref.yard_labor_rate, gold.restoration_cost_cell TO nala_web;
    GRANT INSERT ON member.cost_observation TO nala_web;
    GRANT USAGE ON SEQUENCE member.cost_observation_observation_id_seq TO nala_web;
  END IF;
END $$;
