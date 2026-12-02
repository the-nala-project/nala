-- The Nala Project: migration 52 — curated design traits for the Classic Buyer's Guide (/finder).
-- One row per class and trait, curated by BJ from brochures and class data (business/MEMBERSHIP.md "Classic Buyer's Guide").
-- Traits the finder reads: rig (sloop/cutter/yawl/ketch, may list several: "sloop,yawl"), centerboard (yes/no),
-- draft_ft (number), brightwork (lots/some/little), galley (basic/real), headroom_ft (number), transom (counter/reverse/open).
-- Empty is fine: the finder then works from the hull record (length, years, asking prices) and says what it does not know.
CREATE TABLE ref.design_trait (
    design_id  uuid NOT NULL REFERENCES core.entity(entity_id),
    trait      text NOT NULL CHECK (trait IN ('rig','centerboard','draft_ft','brightwork','galley','headroom_ft','transom')),
    value      text NOT NULL,
    source     text NOT NULL,          -- brochure, class association page, curator's eye (BJ)
    decided_by text NOT NULL DEFAULT CURRENT_USER,
    decided_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (design_id, trait)
);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON ref.design_trait TO nala_web;
  END IF;
END $$;
