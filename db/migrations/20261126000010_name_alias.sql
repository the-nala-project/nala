-- The Nala Project: migration 10 — ref.name_alias: name on a page -> canonical party name (BJ, Nov 26, 2026; decision 47)
-- Curated lookup used by the collector before entities exist ("Chuck Paine" = "C.W. Paine" = "C. W. Paine").
-- The raw name on the page is always kept as the source fact; this table only says which party it means.
-- status: proposed (Claude) -> confirmed (BJ) | ambiguous (depends on the boat: the curator decides per hull)
-- A name NOT in this table is never guessed: it goes to the curator queue.
CREATE TABLE ref.name_alias (
    kind          text   NOT NULL CHECK (kind IN ('designer','builder')),
    alias         citext NOT NULL,                 -- exactly as seen on pages (case-insensitive)
    canonical     text[] NOT NULL CHECK (cardinality(canonical) >= 1),   -- 2+ names = a co-design
    status        text   NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','confirmed','ambiguous')),
    note          text,
    added_on      date   NOT NULL DEFAULT current_date,
    confirmed_by  text,                            -- only BJ confirms
    confirmed_on  date,
    PRIMARY KEY (kind, alias),
    CHECK ((status = 'confirmed') = (confirmed_by IS NOT NULL))
);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note) VALUES
  -- designers
  ('designer','Chuck Paine',                '{Chuck Paine}',              'proposed', 'Charles W. Paine'),
  ('designer','C.W. Paine',                 '{Chuck Paine}',              'proposed', NULL),
  ('designer','C. W. Paine',                '{Chuck Paine}',              'proposed', NULL),
  ('designer','Chuck Paine and Tom Morris', '{Chuck Paine,Tom Morris}',   'proposed', 'Co-design (Morris 45)'),
  ('designer','McCurdy & Rhodes',           '{McCurdy & Rhodes}',         'proposed', 'Firm'),
  ('designer','McCurdy and Rhodes',         '{McCurdy & Rhodes}',         'proposed', NULL),
  ('designer','Sparkman & Stephens',        '{Sparkman & Stephens}',      'proposed', 'Firm'),
  ('designer','Ted Hood Design Group',      '{Ted Hood Design Group}',    'proposed', 'Firm; principal: Ted Hood (link as principal_of, not merged)'),
  ('designer','Bill Tripp',                 '{Bill Tripp Jr.}',           'ambiguous','Bill Tripp Jr. (B-40 designer, d. 1971) vs his son Bill Tripp III: decide per boat by design year'),
  ('designer','Tripp',                      '{Bill Tripp Jr.}',           'ambiguous','Same as Bill Tripp; on a Bermuda 40 it is Jr.'),
  -- builders
  ('builder', 'Hinckley Yachts',            '{Hinckley}',                 'proposed', 'The Hinckley Company'),
  ('builder', 'Hinckley',                   '{Hinckley}',                 'proposed', NULL),
  ('builder', 'Morris Yachts',              '{Morris Yachts}',            'proposed', NULL),
  ('builder', 'Morris',                     '{Morris Yachts}',            'proposed', NULL);
