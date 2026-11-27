-- The Nala Project: migration 39 — "What owners have fitted, by class" (BJ Nov 27, 2026: "that is REAL value there, do that up").
-- Features buyers look for (Starlink, lithium, repower, new rigging...), found in saved listing pages by the equipment reader
-- (collector gear) and shown per class as "x of N listed hulls". Each found feature keeps the words it came from.
-- Patterns are case-insensitive regular expressions on the page's readable text; BJ can edit this table.

CREATE TABLE ref.equipment_feature (
    feature   text PRIMARY KEY,
    label     text NOT NULL,                 -- as shown on the Class Profile
    grp       text NOT NULL CHECK (grp IN ('upgrade','comfort','navigation','sail handling','power')),
    pattern   text NOT NULL,                 -- PostgreSQL / Rust regex, matched case-insensitively
    sort      int NOT NULL DEFAULT 100
);
INSERT INTO ref.equipment_feature (feature, label, grp, pattern, sort) VALUES
  ('repower',        'Repowered (new engine)',          'upgrade',       '\m(re-?powered|repower|new engine|engine replaced|replacement engine)\M', 10),
  ('new_rigging',    'Standing rigging renewed',        'upgrade',       '\m(new|replaced|renewed)\s+(standing\s+)?rigging\M|\mrigging\s+(replaced|renewed)\M', 20),
  ('new_sails',      'New sails',                       'upgrade',       '\mnew\s+(main|mainsail|genoa|jib|headsail|sails|sail inventory)\M', 30),
  ('lithium',        'Lithium batteries',               'power',         '\m(lithium|lifepo4)\M', 40),
  ('solar',          'Solar panels',                    'power',         '\msolar\s+(panel|panels|array|charging)\M', 50),
  ('generator',      'Generator',                       'power',         '\m(generator|genset)\M', 60),
  ('starlink',       'Starlink satellite internet',     'navigation',    '\mstarlink\M', 70),
  ('chartplotter',   'Chartplotter',                    'navigation',    '\m(chart\s?plotter|multi-?function display|mfd)\M', 80),
  ('radar',          'Radar',                           'navigation',    '\mradar\M', 90),
  ('ais',            'AIS',                             'navigation',    '\mAIS\M', 100),
  ('autopilot',      'Autopilot',                       'navigation',    '\m(auto\s?pilot|autohelm)\M', 110),
  ('electric_winch', 'Electric winches',                'sail handling', '\m(electric|powered)\s+(primary\s+|primaries\s+|halyard\s+|self-?tailing\s+)?winch(es)?\M', 120),
  ('furling_main',   'In-mast or in-boom furling main', 'sail handling', '\m(in-?mast|in-?boom)\s+furl|\mleisure\s?furl\M', 130),
  ('bow_thruster',   'Bow thruster',                    'sail handling', '\mbow\s+thruster\M', 140),
  ('watermaker',     'Watermaker',                      'comfort',       '\m(water\s?maker|desalinator)\M', 150),
  ('air_con',        'Air conditioning',                'comfort',       '\m(air[- ]?condition(ing|er)?|reverse[- ]cycle)\M', 160),
  ('heating',        'Cabin heating',                   'comfort',       '\m(diesel\s+heat(er|ing)?|cabin\s+heat(er|ing)|espar|webasto|eberspacher)\M', 170),
  ('refrigeration',  'Refrigeration',                   'comfort',       '\m(refrigerat(ion|or)|fridge|freezer)\M', 180),
  ('davits',         'Dinghy davits',                   'comfort',       '\mdavits?\M', 190);

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('feature', '{hull}', 'json', NULL, true, '{"feature", "label", "mention"}: a fitted feature named in a listing (ref.equipment_feature)')
ON CONFLICT (attribute) DO NOTHING;

-- modern-era makers buyers ask about (premium flag stays BJ's call)
INSERT INTO ref.equipment_maker (maker, category, aliases, note) VALUES
  ('Starlink', 'electronics', '{}', 'satellite internet'),
  ('Iridium', 'electronics', '{}', 'satellite phone'),
  ('Torqeedo', 'engines', '{}', 'electric propulsion'),
  ('Oceanvolt', 'engines', '{}', 'electric propulsion'),
  ('ePropulsion', 'engines', '{Epropulsion}', 'electric outboards'),
  ('Battle Born', 'electrical', '{"Battle Born Batteries"}', 'lithium batteries'),
  ('Lithionics', 'electrical', '{}', 'lithium batteries'),
  ('Balmar', 'electrical', '{}', 'alternators, regulators'),
  ('Northern Lights', 'electrical', '{}', 'generators'),
  ('Fischer Panda', 'electrical', '{}', 'generators')
ON CONFLICT (maker) DO NOTHING;
