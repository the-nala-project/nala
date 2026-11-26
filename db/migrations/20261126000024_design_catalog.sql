-- The Nala Project: migration 24 — design catalog from the registries (decision 57, BJ Nov 26, 2026: "Yes, build it").
-- Boats of one model cluster at one size. Each cluster (builder + registered length to the foot) is a candidate model.
-- BJ names it and marks it sail / power / skip in the console. A sail cluster becomes (or joins) a design, and its
-- registered size feeds the fleet registers. Same model name on two clusters = one design.

CREATE TABLE ref.design_cluster (
    cluster_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    builder           text NOT NULL,          -- builder party label, e.g. 'Sabre Yachts'
    length_ft         int  NOT NULL,          -- registered length, rounded to the foot (the cluster key)
    median_len        numeric,                -- registered length (median of the cluster)
    median_beam       numeric,
    year_from         int,
    year_to           int,
    boats             int  NOT NULL,
    examples          text,                   -- a few vessel names
    existing_designs  text,                   -- designs already on file that fit (hint for BJ)
    source            text,                   -- 'USCG 2026-11'
    status            text NOT NULL DEFAULT 'new' CHECK (status IN ('new','sail','power','skip')),
    model_name        text,                   -- BJ's name, e.g. 'Sabre 34'
    design_id         uuid REFERENCES core.entity(entity_id),
    decided_by        text,
    decided_at        timestamptz,
    UNIQUE (builder, length_ft)
);
COMMENT ON TABLE ref.design_cluster IS 'Candidate models from registry size clusters; BJ names and classifies them (decision 57).';

-- Business rule (BJ Nov 26, 2026): high-end power boats are out of scope ("stink pots"), however fine.
-- Brands are excluded wherever a builder name is seen; models are power lines of builders we track (BJ marks their
-- size groups Power in the design catalog; the scope gate already drops them from broker listings).
CREATE TABLE ref.power_exclusion (
    name      citext PRIMARY KEY,
    kind      text NOT NULL CHECK (kind IN ('brand','model')),
    note      text,
    added_on  date NOT NULL DEFAULT current_date,
    added_by  text NOT NULL DEFAULT 'BJ'
);
INSERT INTO ref.power_exclusion (name, kind, note, added_on) VALUES
  ('Hunt',           'brand', 'Hunt Yachts (power)', '2026-11-26'),
  ('Grand Banks',    'brand', 'trawlers / power', '2026-11-26'),
  ('Fleming',        'brand', 'Fleming Yachts (power)', '2026-11-26'),
  ('Palm Beach',     'brand', 'Palm Beach Motor Yachts (BJ said "palm coast"; confirm)', '2026-11-26'),
  ('Talaria',        'brand', 'Hinckley''s power line (The Talaria Company)', '2026-11-26'),
  ('Picnic Boat',    'model', 'Hinckley Picnic Boat (jet power)', '2026-11-26'),
  ('WhisperJet',     'model', 'Little Harbor WhisperJet (power)', '2026-11-26'),
  ('Salon Express',  'model', 'Sabre Salon Express (power)', '2026-11-26');
