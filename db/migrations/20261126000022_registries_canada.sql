-- The Nala Project: migration 22 — registries beyond the USCG, starting with Canada (decision 56, BJ Nov 26, 2026: "Yes, build it").
-- 1. ref.builder_mic: the 3-letter manufacturer code at the start of a HIN -> one of our builders. Learned from the
--    USCG file (which has HIN and builder name); BJ confirms each, like ref.name_alias. Only confirmed codes are used.
-- 2. bronze.registry_snapshot / bronze.registry_vessel: one table for every country's register (region-grouped).
--    Canada first (Transport Canada Large Vessels register, Open Government Licence - Canada). USCG moves in later.
-- 3. attribute 'registration': {registry, number} — a boat can hold several over its life (US, then Canada …).

INSERT INTO ref.site_policy VALUES
  ('https://open.canada.ca','Transport Canada: Canadian Register of Large Vessels (open data)','2026-11-26',
   'allowed (Crawl-delay 20)','no','https://open.canada.ca/en/open-government-licence-canada',
   'Open Government Licence - Canada: copy, adapt and use commercially with attribution. Files from opendatatc.tc.canada.ca. BJ OK''d the download Nov 26, 2026. No owner or builder columns in the file.',
   'GREEN_LICENSED','Confirmed by BJ 2026-11-26 (Claude read licence)')
ON CONFLICT (site) DO NOTHING;

CREATE TABLE ref.builder_mic (
    mic           text PRIMARY KEY CHECK (mic ~ '^[A-Z0-9]{3}$'),
    builder       text NOT NULL,              -- party label of the builder in core.entity, e.g. 'Hinckley'
    status        text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','confirmed','ambiguous')),
    seen          int,                        -- USCG boats with this code and this builder when proposed
    example       text,                       -- the USCG builder spelling seen most
    note          text,
    confirmed_by  text,
    confirmed_on  date
);

-- Proposals: each code seen on 2+ USCG boats whose builder text contains a confirmed spelling of one of our builders
INSERT INTO ref.builder_mic (mic, builder, seen, example, note)
SELECT DISTINCT ON (mic) mic, builder, n, example, 'learned from USCG ' || snap
  FROM (
    SELECT left(upper(regexp_replace(v.hin, '[^A-Za-z0-9]', '', 'g')), 3) AS mic,
           p.label AS builder, count(*) AS n, mode() WITHIN GROUP (ORDER BY v.builder) AS example, v.snapshot AS snap
      FROM bronze.uscg_vessel v
      JOIN core.entity p ON p.entity_type = 'party' AND p.merged_into IS NULL
       AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'hull_built_by'
                      AND r.recorded_to IS NULL AND r.status <> 'rejected')
      JOIN LATERAL (SELECT p.label AS s UNION SELECT a.alias FROM ref.name_alias a
                     WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)) sp ON true
     WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
       AND v.hin ~ '^[A-Za-z]{3}'
       AND length(regexp_replace(upper(sp.s), '[^A-Z0-9]', '', 'g')) >= 4
       AND regexp_replace(upper(coalesce(v.builder, '')), '[^A-Z0-9]', '', 'g')
           LIKE '%' || regexp_replace(upper(sp.s), '[^A-Z0-9]', '', 'g') || '%'
     GROUP BY 1, 2, 5
    HAVING count(*) >= 2
  ) x
 ORDER BY mic, n DESC;

CREATE TABLE bronze.registry_snapshot (
    registry    text NOT NULL,                -- 'CA-TC' (Transport Canada) …
    snapshot    text NOT NULL,                -- 'YYYY-MM' of the file
    region      text NOT NULL CHECK (region IN ('US','Canada','Caribbean/Mexico/Gulf','Europe','Other')),
    file_name   text NOT NULL,
    sha256      text NOT NULL,
    rows_read   int  NOT NULL,
    rows_kept   int  NOT NULL,
    source_id   bigint REFERENCES bronze.source(source_id),
    loaded_at   timestamptz NOT NULL DEFAULT now(),
    loaded_by   text NOT NULL DEFAULT current_user,
    PRIMARY KEY (registry, snapshot)
);

-- Vessel particulars only. No person-name or address columns, ever (standing rule).
CREATE TABLE bronze.registry_vessel (
    registry      text NOT NULL,
    snapshot      text NOT NULL,
    registry_id   text NOT NULL,              -- that country's official number
    vessel_name   text,
    hin           text,
    mic           text,                       -- first 3 letters of the HIN (builder code)
    hull_number   text,
    build_year    int,
    port          text,                       -- port of registry
    descriptor    text,                       -- 'PLEASURE CRAFT', …
    material      text,
    propulsion    text,                       -- Canada: 'AUXILIARY' = sail with engine, 'SAIL'
    length_ft     numeric,                    -- converted from metres where needed
    breadth_ft    numeric,
    gross_ton     numeric,
    PRIMARY KEY (registry, snapshot, registry_id),
    FOREIGN KEY (registry, snapshot) REFERENCES bronze.registry_snapshot (registry, snapshot)
);
CREATE INDEX registry_vessel_mic_idx ON bronze.registry_vessel (mic);
CREATE INDEX registry_vessel_hin_idx ON bronze.registry_vessel (hin);

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('registration', '{hull}', 'json', NULL, true,
   '{"registry": "CA-TC", "number": "801441"}: a national registration; several over a boat''s life (decision 56)')
ON CONFLICT (attribute) DO NOTHING;
