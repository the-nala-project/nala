-- The Nala Project: migration 19 — US Coast Guard documented vessels (decision 53, BJ Nov 26, 2026).
-- Source: "Merchant Vessels of the United States" monthly file (www.dco.uscg.mil). Site policy: public information,
-- may be copied; bot protection blocks scripts, so BJ downloads the file BY HAND each month (RED_MANUAL).
-- PERSONAL OWNER DATA IS NEVER STORED: no person names, no addresses. Organization owners (LLC, corporation) ARE kept
-- (BJ Nov 26: an LLC + Delaware hailing port usually means a charter / tax-shelter boat = pedigree signal).

INSERT INTO ref.site_policy VALUES
  ('https://www.dco.uscg.mil','U.S. Coast Guard: Merchant Vessels of the United States','2026-11-26',
   'allowed (/Portals/ data files not disallowed)','yes (Akamai: scripted requests get 403)',
   'https://www.uscg.mil/disclaim/',
   'Public information, may be distributed or copied. Circumventing security features is prohibited: NO scripted download, ever. BJ downloads the monthly tab-separated file in his browser; the loader reads the saved copy only. Personal owner names/addresses removed by USCG since 2017; Nala keeps organization owners (LLC) and hailing port, never addresses.',
   'RED_MANUAL','Confirmed by BJ 2026-11-26 (Claude read site policy)')
ON CONFLICT (site) DO NOTHING;

-- One row per monthly file BJ loads
CREATE TABLE bronze.uscg_snapshot (
    snapshot     text PRIMARY KEY CHECK (snapshot ~ '^[0-9]{4}-[0-9]{2}$'),   -- '2026-11'
    file_name    text NOT NULL,
    sha256       text NOT NULL,
    rows_read    int  NOT NULL,
    rows_kept    int  NOT NULL,
    source_id    bigint REFERENCES bronze.source(source_id),
    loaded_at    timestamptz NOT NULL DEFAULT now(),
    loaded_by    text NOT NULL DEFAULT current_user
);

-- Vessel particulars (sail vessels and boats by builders Nala tracks) + organization owner only. No person or address columns.
CREATE TABLE bronze.uscg_vessel (
    snapshot            text NOT NULL REFERENCES bronze.uscg_snapshot(snapshot),
    vessel_id           text NOT NULL,          -- MISLE key (stable within USCG)
    official_number     text,
    vessel_name         text,
    call_sign           text,
    hull_number         text,                   -- builder's hull number
    hin                 text,
    service             text,
    length_ft           numeric,                -- REGISTERED (tonnage) length, not LOA
    breadth_ft          numeric,
    depth_ft            numeric,
    gross_ton           numeric,
    builder             text,
    shipyard            text,
    build_year          int,
    build_state         text,
    build_country       text,
    hailing_port        text,                   -- city on the transom (BJ: key to how the boat is used)
    hailing_port_state  text,
    owner_org_name      text,                   -- ONLY when the owner is an organization (LLC, charter firm). BJ Nov 26: keep.
    owner_org_type      text,                   -- e.g. 'Corporation', 'LLC'. Personal names are never stored.
    endorsements        text,                   -- e.g. 'Recreation' or 'Coastwise Unrestricted, Recreation' (coastwise = may carry paying passengers: charter signal)
    propulsion_type     text,
    hull_material       text,
    cod_status          text,
    PRIMARY KEY (snapshot, vessel_id)
);
CREATE INDEX uscg_vessel_match_idx ON bronze.uscg_vessel (build_year, (regexp_replace(upper(vessel_name), '[^A-Z0-9]', '', 'g')));
CREATE INDEX uscg_vessel_on_idx    ON bronze.uscg_vessel (official_number);

COMMENT ON TABLE bronze.uscg_vessel IS 'USCG documented vessels, one monthly snapshot per load. Organization owners only; NEVER add person-name or address columns (standing rule).';
