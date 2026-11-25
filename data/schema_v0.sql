-- The Nala Project: catalog schema v0 (DRAFT for review with Bernard, Nov 25, 2026)
-- Target: Azure Database for PostgreSQL Flexible Server (decision 21).
-- Derived from research/COMPARISON_ANNA_NALA_LAMLASH.md: "D#" comments point to its distinctions table.
-- Not yet run against a database. Member, media and cost tables come in v1 (see DATA_DICTIONARY.md).

CREATE EXTENSION IF NOT EXISTS vector;     -- pgvector, for document search later
CREATE EXTENSION IF NOT EXISTS citext;

-- ---------- Enums ----------
CREATE TYPE build_type     AS ENUM ('one_off', 'semi_custom_series', 'production', 'production_customized');   -- D1
CREATE TYPE party_role     AS ENUM ('brand', 'hull_builder', 'finisher', 'designer', 'interior_designer',
                                    'project_manager', 'spar_maker', 'refit_yard', 'broker');                 -- D3
CREATE TYPE keel_type      AS ENUM ('fin', 'full', 'keel_centerboard', 'pure_centerboard', 'bulb', 'lifting'); -- D5
CREATE TYPE rig_type       AS ENUM ('sloop', 'cutter', 'yawl', 'ketch', 'schooner', 'cat');
CREATE TYPE spec_basis     AS ENUM ('designed', 'as_built', 'measured', 'after_refit', 'broker_claimed', 'class_proxy'); -- D9
CREATE TYPE owner_type     AS ENUM ('private', 'institution', 'charity', 'company', 'syndicate', 'unknown');  -- D11
CREATE TYPE listing_status AS ENUM ('active', 'withdrawn', 'sold', 'not_for_sale', 'unknown');
CREATE TYPE confidence     AS ENUM ('confirmed', 'multi_source', 'single_source', 'proxy', 'disputed');

-- ---------- Sources (every fact points here) ----------
CREATE TABLE source (
    source_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tag           text,                          -- e.g. 'WB', 'YW', 'PERRY'
    url           text,
    title         text,
    publisher     text,
    published_on  date,
    retrieved_at  timestamptz NOT NULL DEFAULT now(),
    content_hash  text,
    kind          text CHECK (kind IN ('builder','designer','press','broker','class_data','registry','owner','other'))
);

-- ---------- Parties: builders, designers, yards, brokers (firms or people) ----------
CREATE TABLE party (
    party_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       text NOT NULL,
    kind       text NOT NULL CHECK (kind IN ('firm','person')),
    country    char(2),                          -- ISO 3166; 'TW' allowed, 'CN' builds excluded at hull level
    city       text,
    active_from int,
    active_to   int,
    notes      text
);

-- ---------- Designs and classes ----------
CREATE TABLE design (
    design_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          text NOT NULL,                 -- 'Seguin 52', 'Little Harbor 58', 'ANNA (one-off)'
    designer_id   bigint REFERENCES party,
    design_no     text,                          -- e.g. S&S design number
    year          int,
    parent_design_id bigint REFERENCES design,   -- LH 59 derived from LH 58/60 (D2)
    brand         citext                         -- checked against banned_brand
);

-- ---------- Admission standard (decision 23, ADMISSION_STANDARD.md) ----------
CREATE TABLE banned_brand (
    brand      citext PRIMARY KEY,             -- 'Hunter'
    added_on   date NOT NULL DEFAULT current_date,
    added_by   text NOT NULL DEFAULT 'Bernard'
);

INSERT INTO banned_brand (brand) VALUES
    ('Hunter'), ('Catalina'), ('Beneteau'), ('Jeanneau'), ('Bavaria');

CREATE TABLE model_admission (
    admission_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    design_id    bigint NOT NULL REFERENCES design,
    tier         smallint CHECK (tier BETWEEN 1 AND 3),
    decision     text NOT NULL CHECK (decision IN ('admitted','rejected','pending','banned')),
    points_met   text[],                       -- {P1,P2,P3,...}
    pedigree_exception boolean NOT NULL DEFAULT false,  -- admitted below the $200K all-in floor
    reasons      text,
    approved_by  text,                         -- 'Bernard'
    decided_on   date NOT NULL DEFAULT current_date,
    superseded_by bigint REFERENCES model_admission    -- re-scoring keeps history
);
CREATE INDEX ON model_admission (design_id, decided_on DESC);

CREATE TABLE admission_evidence (              -- every point needs a source
    admission_id bigint REFERENCES model_admission ON DELETE CASCADE,
    point        text NOT NULL CHECK (point IN ('P1','P2','P3','P4','P5','P6','HARD')),
    note         text,
    source_id    bigint REFERENCES source,
    PRIMARY KEY (admission_id, point, source_id)
);

-- ---------- Hulls (one row per physical boat) ----------
CREATE TABLE hull (
    hull_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    design_id      bigint REFERENCES design,
    build_type     build_type NOT NULL,                                   -- D1
    year_built     int,
    launched_on    date,
    build_country  char(2) NOT NULL,
    hull_no        text,
    rig            rig_type,
    keel           keel_type,                                             -- D5
    flag_state     char(2),                                               -- D10
    duty_status    text CHECK (duty_status IN ('us_duty_paid','foreign_duty_unpaid','unknown')),
    -- No PRC builds (decision 7). Hong Kong builds allowed only before the 1 Jul 1997 handover (decision 29);
    -- 1997 HK hulls are excluded here and go to curator review with their exact build date.
    in_scope       boolean GENERATED ALWAYS AS (
                     build_country <> 'CN'
                     AND NOT (build_country = 'HK' AND COALESCE(year_built, 9999) >= 1997)
                   ) STORED,
    notes          text
);

CREATE TABLE hull_name (                       -- names change over time
    hull_id   bigint REFERENCES hull ON DELETE CASCADE,
    name      citext NOT NULL,
    from_date date,
    to_date   date,
    PRIMARY KEY (hull_id, name)
);

CREATE TABLE hull_identifier (
    hull_id bigint REFERENCES hull ON DELETE CASCADE,
    kind    text CHECK (kind IN ('HIN','USCG_DOC','MMSI','IMO','SAIL_NO','YATCO_ID')),
    value   text NOT NULL,
    PRIMARY KEY (kind, value)
);

CREATE TABLE hull_party (                      -- D3: who did what on this hull
    hull_id   bigint REFERENCES hull ON DELETE CASCADE,
    party_id  bigint REFERENCES party,
    role      party_role NOT NULL,
    source_id bigint REFERENCES source,
    PRIMARY KEY (hull_id, party_id, role)
);

CREATE TABLE hull_deviation (                  -- D2: hull differs from its base design
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'loa', 'air_draft', 'aft_deck'
    base_value  text,
    hull_value  text,
    reason      text,                          -- 'clear 75 ft bridges'
    source_id   bigint REFERENCES source
);

-- ---------- Specs: one row per basis per date (D9) ----------
CREATE TABLE spec (
    spec_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id        bigint REFERENCES hull ON DELETE CASCADE,
    design_id      bigint REFERENCES design,   -- class-level specs (proxies) hang here
    basis          spec_basis NOT NULL,
    effective_from date,
    loa_ft numeric(6,2), lwl_ft numeric(6,2), beam_ft numeric(5,2),
    draft_min_ft numeric(5,2), draft_max_ft numeric(5,2),            -- D5: board up / down
    air_draft_ft numeric(6,2),
    displacement_lb numeric(9), ballast_lb numeric(9),
    sail_area_sqft numeric(7,1), i_ft numeric(6,2), j_ft numeric(6,2), p_ft numeric(6,2), e_ft numeric(6,2),
    fuel_gal numeric(6), water_gal numeric(6), holding_gal numeric(6),
    staterooms smallint, heads smallint, berths smallint,
    source_id      bigint REFERENCES source,
    CHECK (hull_id IS NOT NULL OR design_id IS NOT NULL),
    -- Derived ratios (SPECS_AND_RATINGS.md)
    hull_speed_kn  numeric GENERATED ALWAYS AS (1.34 * sqrt(lwl_ft)) STORED,
    d_l            numeric GENERATED ALWAYS AS ((displacement_lb / 2240.0) / power(lwl_ft / 100.0, 3)) STORED,
    sa_d           numeric GENERATED ALWAYS AS (sail_area_sqft / power(displacement_lb / 64.0, 2.0/3)) STORED,
    csf            numeric GENERATED ALWAYS AS (beam_ft / power(displacement_lb / 64.0, 1.0/3)) STORED,
    comfort_ratio  numeric GENERATED ALWAYS AS (displacement_lb / (0.65 * (0.7*lwl_ft + 0.3*loa_ft) * power(beam_ft, 4.0/3))) STORED,
    ballast_ratio  numeric GENERATED ALWAYS AS (ballast_lb / NULLIF(displacement_lb, 0)) STORED
);

-- ---------- Construction (D4) ----------
CREATE TABLE construction (
    hull_id       bigint PRIMARY KEY REFERENCES hull ON DELETE CASCADE,
    hull_material text,                        -- 'wood_composite', 'frp', 'aluminum', 'steel'
    methods       text[],                      -- {cold_molded, vacuum_infused, cnc_mold, cnc_modules}
    resin         text,                        -- 'epoxy', 'vinylester', 'polyester'
    deck          text,
    source_id     bigint REFERENCES source
);

CREATE TABLE laminate_layer (
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    layer_no    smallint NOT NULL,             -- 1 = innermost
    material    text NOT NULL,                 -- 'Douglas fir V-groove strip', 'western red cedar veneer'
    thickness_in numeric(5,3),
    orientation text,                          -- 'longitudinal', 'diagonal', 'biaxial'
    source_id   bigint REFERENCES source,
    PRIMARY KEY (hull_id, layer_no)
);

-- ---------- Rig (D6) and equipment (D7) ----------
CREATE TABLE rig_detail (
    hull_id          bigint REFERENCES hull ON DELETE CASCADE,
    effective_from   date,
    spar_maker_id    bigint REFERENCES party,
    mast_material    text,                     -- 'carbon', 'aluminum', 'unknown'
    standing_rigging text,                     -- 'carbon uni', 'rod', 'wire'
    spreaders        smallint,
    main_furling     text,                     -- 'in_boom', 'in_mast', 'none'
    headsail         text,                     -- 'self_tacking', 'non_overlapping', 'genoa_135'
    source_id        bigint REFERENCES source
);

CREATE TABLE equipment (
    hull_id      bigint REFERENCES hull ON DELETE CASCADE,
    category     text NOT NULL,                -- 'engine', 'generator', 'anchor_system', 'boarding', 'battery', 'hvac', 'nav'
    make         text,
    model        text,
    rating       text,                         -- '160 hp', '7 kW'
    installed_on date,
    removed_on   date,
    source_id    bigint REFERENCES source
);

-- ---------- Claims: conflicting facts are kept, not overwritten (D8) ----------
CREATE TABLE claim (
    claim_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'launched_on', 'engine_hp', 'loa_ft'
    value       text NOT NULL,
    source_id   bigint NOT NULL REFERENCES source,
    confidence  confidence NOT NULL,
    is_accepted boolean NOT NULL DEFAULT false,
    note        text
);
CREATE UNIQUE INDEX one_accepted_claim ON claim (hull_id, field) WHERE is_accepted;

-- ---------- Point-in-time observations (D14) ----------
CREATE TABLE observation (
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    field       text NOT NULL,                 -- 'engine_hours', 'location', 'condition'
    value       text NOT NULL,
    observed_on date,
    source_id   bigint REFERENCES source
);

-- ---------- Ownership without identities (D11) ----------
CREATE TABLE ownership_period (
    hull_id    bigint REFERENCES hull ON DELETE CASCADE,
    owner_type owner_type NOT NULL,
    from_date  date,
    to_date    date,
    home_port  text,
    source_id  bigint REFERENCES source
);

-- ---------- Market (D10) ----------
CREATE TABLE listing (
    listing_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id     bigint REFERENCES hull ON DELETE CASCADE,
    broker_id   bigint REFERENCES party,
    listed_on   date,
    removed_on  date,
    location    text,
    ask_price   numeric(12,2),
    currency    char(3) DEFAULT 'USD',
    status      listing_status NOT NULL DEFAULT 'unknown',
    sale_terms  text,                          -- 'lease_to_own', 'auction', 'standard'
    restriction text,                          -- 'not for sale/charter to US residents in US waters'
    source_id   bigint REFERENCES source
);

-- ---------- Brokers, listing syndication, site policy (decision 33, research/BROKERS.md) ----------
CREATE TABLE broker_licence (
    party_id   bigint REFERENCES party ON DELETE CASCADE,   -- the broker (person)
    authority  text NOT NULL,                              -- e.g. 'FL DBPR yacht & ship broker'
    licence_no text,
    valid_to   date,
    source_id  bigint REFERENCES source,
    PRIMARY KEY (party_id, authority)
);

CREATE TABLE listing_appearance (                -- one listing contract shows up on many sites
    listing_id    bigint REFERENCES listing ON DELETE CASCADE,
    platform      text NOT NULL,                   -- 'broker_site', 'YATCO', 'IYBA MLS', 'YouTube', …
    platform_id   text,                            -- e.g. YATCO 272424, YouTube video id
    url           text,
    first_seen    timestamptz NOT NULL DEFAULT now(),
    last_seen     timestamptz,
    ask_price     numeric(12,2),                   -- price as shown on that appearance
    source_id     bigint REFERENCES source,
    PRIMARY KEY (listing_id, platform, platform_id)
);

CREATE TABLE site_policy (                       -- may the collector touch this site? (tools/site_policy_check.py)
    site        text PRIMARY KEY,                  -- base URL
    party_id    bigint REFERENCES party,
    checked_on  date NOT NULL,
    robots      text,                              -- allowed / disallowed / none / unreachable
    bot_protection boolean,
    tos_url     text,
    tos_flags   text,
    verdict     text NOT NULL CHECK (verdict IN ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','GREEN_LICENSED')),
    reviewed_by text,                              -- Bernard, after reading the ToS
    notes       text
);

CREATE TABLE media_channel (                     -- e.g. a broker's YouTube channel; link/embed only (decision 16)
    party_id    bigint REFERENCES party ON DELETE CASCADE,
    platform    text NOT NULL,                     -- 'YouTube', 'Vimeo', …
    channel_url text NOT NULL,
    PRIMARY KEY (party_id, platform)
);

-- ---------- Events: races, launches, refits, incidents (D13) ----------
CREATE TABLE event (
    event_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hull_id    bigint REFERENCES hull ON DELETE CASCADE,
    kind       text NOT NULL CHECK (kind IN ('launch','race','refit','survey','incident','passage','award','donation')),
    event_date date,
    title      text,
    result     text,                           -- 'first place, Spirit of Tradition'
    yard_id    bigint REFERENCES party,
    details    jsonb,
    source_id  bigint REFERENCES source
);

-- ---------- Data quality per hull (D15) ----------
CREATE VIEW hull_quality AS
SELECT h.hull_id,
       count(DISTINCT c.source_id)                                AS sources,
       count(*) FILTER (WHERE c.confidence = 'disputed')          AS disputed_claims,
       count(*) FILTER (WHERE c.confidence = 'proxy')             AS proxy_claims
FROM hull h LEFT JOIN claim c USING (hull_id)
GROUP BY h.hull_id;
