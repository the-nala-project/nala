-- The Nala Project: migration 26 — images (BJ Nov 26, 2026: sail plan, line drawing, sailing shot, interior per model).
-- Only public-domain or properly licensed images, each with its licence, author and credit (never broker photos,
-- never watermark-stripped). Images show a SISTER SHIP of the model (or a designer's work), not a specific boat,
-- unless depicts = 'boat'. BJ approves each one (status) before it appears on a Pedigree Report.

CREATE TABLE bronze.image (
    image_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sha256        text NOT NULL UNIQUE,
    depicts       text NOT NULL CHECK (depicts IN ('sistership','designer_work','boat')),
    kind          text NOT NULL CHECK (kind IN ('photo','brochure','sail_plan','line_drawing','interior','portrait','logo')),
    subject       text NOT NULL,                       -- model or designer as named when collected, e.g. 'Hinckley Bermuda 40'
    design_id     uuid REFERENCES core.entity(entity_id),
    party_id      uuid REFERENCES core.entity(entity_id),
    source        text NOT NULL,                       -- 'Wikimedia Commons'
    title         text,
    page_url      text,                                -- the image's page at the source (licence proof)
    file_url      text,
    local_path    text NOT NULL,                       -- bronze_local/images/...
    mime          text,
    width         int,
    height        int,
    license       text NOT NULL,                       -- 'CC0', 'Public domain', 'CC BY 4.0', 'CC BY-SA 4.0'
    license_url   text,
    author        text,
    credit        text,                                -- the credit line to show
    status        text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','accepted','rejected')),
    decided_by    text,
    decided_at    timestamptz,
    loaded_at     timestamptz NOT NULL DEFAULT now(),
    CHECK (license ~* '^(public domain|pd|cc0|cc[- ]by)')
);
CREATE INDEX image_design_idx ON bronze.image (design_id);
COMMENT ON TABLE bronze.image IS 'Freely licensed images with credits; sister-ship by default; curator approves (BJ Nov 26, 2026).';
