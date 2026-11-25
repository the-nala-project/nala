-- The Nala Project: migration 3 — sources (bronze metadata), reference data, policies, attribute catalog seed
-- Raw files live in Azure Blob container "bronze"; this table holds their metadata and provenance.

CREATE TABLE bronze.source (
    source_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tag              text,                    -- short cite tag used in research files, e.g. 'WB', 'YW', 'LRY-1980'
    kind             text NOT NULL CHECK (kind IN ('builder','designer','press','broker','registry','archive',
                       'class_data','video','owner','curator','book','other')),
    url              text,
    title            text,
    publisher        text,
    published_on     date,
    fetched_at       timestamptz,
    content_hash     text,                    -- sha256 of the raw bytes in Blob
    blob_path        text,                    -- e.g. bronze/lloyds/1980/LRY_1980.txt
    http_status      int,
    policy_verdict   text,                    -- site_policy verdict at fetch time (decision 33/35)
    rights_note      text,                    -- 'facts only', 'link/embed only', 'licensed feed', 'public domain'
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (url, content_hash)
);
CREATE TRIGGER source_no_update BEFORE UPDATE OR DELETE ON bronze.source
  FOR EACH ROW EXECUTE FUNCTION core.forbid_change();   -- a re-fetch is a new row

ALTER TABLE core.change_log   ADD CONSTRAINT change_log_source_fk FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);
ALTER TABLE core.claim        ADD CONSTRAINT claim_source_fk      FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);
ALTER TABLE core.relationship ADD CONSTRAINT rel_source_fk        FOREIGN KEY (source_id) REFERENCES bronze.source(source_id);

CREATE FUNCTION bronze.source_logged() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO core.change_log (event_type, source_id, actor, payload)
  VALUES ('source_captured', NEW.source_id, current_user,
          jsonb_build_object('kind', NEW.kind, 'url', NEW.url, 'hash', NEW.content_hash, 'verdict', NEW.policy_verdict));
  RETURN NEW;
END $$;
CREATE TRIGGER source_log AFTER INSERT ON bronze.source FOR EACH ROW EXECUTE FUNCTION bronze.source_logged();

-- ---------------------------------------------------------------------------
-- Reference data (curated by Bernard; decisions 23, 29, 30, 33-35)
-- ---------------------------------------------------------------------------
CREATE TABLE ref.banned_brand (
    brand     citext PRIMARY KEY,
    added_on  date NOT NULL DEFAULT current_date,
    added_by  text NOT NULL DEFAULT 'Bernard'
);
INSERT INTO ref.banned_brand (brand, added_on) VALUES
  ('Hunter','2026-11-25'),('Catalina','2026-11-25'),('Beneteau','2026-11-25'),('Jeanneau','2026-11-25'),('Bavaria','2026-11-25');

CREATE TABLE ref.origin_region (               -- decision 30: build-origin preference
    region_code  text PRIMARY KEY,
    rank         smallint NOT NULL,
    name         text NOT NULL,
    areas        text[] NOT NULL               -- US states / Canadian provinces / countries
);
INSERT INTO ref.origin_region VALUES
  ('NE',   1, 'Maine / New England',             ARRAY['ME','NH','VT','MA','RI','CT']),
  ('PNW',  1, 'Pacific Northwest',               ARRAY['WA','OR','BC']),
  ('US',   2, 'Rest of USA',                     ARRAY['US']),
  ('CA',   3, 'Rest of Canada',                  ARRAY['CA']),
  ('EU',   4, 'Europe',                          ARRAY['NL','DE','FI','SE','DK','NO','GB','FR','IT','ES']),
  ('ASIA', 5, 'Hong Kong (pre-1997) and Taiwan', ARRAY['HK','TW']);

CREATE TABLE ref.origin_override (              -- named builder boosts (only Bernard adds)
    brand    citext PRIMARY KEY,
    rank     smallint NOT NULL,
    reason   text,
    added_on date NOT NULL DEFAULT current_date
);
INSERT INTO ref.origin_override VALUES ('Tartan', 1, 'Maine boost (Bernard)', '2026-11-25');

CREATE TABLE ref.site_policy (                  -- decisions 33-35; tools/site_policy_check.py
    site            text PRIMARY KEY,
    firm            text,
    checked_on      date NOT NULL,
    robots          text,
    bot_protection  text,
    tos_url         text,
    tos_flags       text,
    verdict         text NOT NULL CHECK (verdict IN ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','GREEN_LICENSED')),
    reviewed_by     text
);

INSERT INTO ref.site_policy VALUES
  ('https://www.hinckleyyachts.com','Hinckley Yacht Brokerage','2026-11-25','allowed','no','https://www.hinckleyyachts.com/privacy-legal/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.sparkmanstephens.com','Sparkman & Stephens brokerage','2026-11-25','disallowed','no',NULL,NULL,'RED_ROBOTS','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.concordiaboats.com','Concordia Company brokerage','2026-11-25','allowed','no',NULL,'No terms of use on site (Squarespace; footer has contact only). robots allows. Facts only; ask first as a priority partner.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://brokerage.brooklinboatyard.com','Brooklin Boat Yard brokerage','2026-11-25','allowed','no',NULL,'No terms of use on brokerage site; robots allows. Facts only; ask first as a priority partner.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.wellingtonyachts.com','Wellington Yacht Partners','2026-11-25','allowed','no',NULL,'Only a privacy policy (no anti-automation clause); robots allows our crawler. Facts only; outreach draft pending.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.berthoninternational.com','Berthon USA (Berthon International)','2026-11-25','allowed','no',NULL,'No terms page found (common paths 404, none in footer); robots allows. Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://stoningtonyachtsales.com','Stonington Yacht Sales','2026-11-25','none (403)','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://ecys.com','East Coast Yacht Sales','2026-11-25','none (200)','no',NULL,'Privacy policy + website security statement only; no anti-automation clause; no robots.txt restrictions. Facts only. Note: plain curl TLS connection failed earlier; use a standard HTTP client.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.lymanmorse.com','Lyman-Morse brokerage','2026-11-25','none (403)','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.denisonyachtsales.com','Denison Yacht Sales','2026-11-25','allowed','no',NULL,'Acceptable Use Policy (Termly iframe): bans systematically retrieving data to compile a database/directory without written permission; bans robots, scrapers, data mining. Partnership only.','RED_TOS','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.worthavenueyachts.com','Worth Avenue Yachts','2026-11-25','allowed','no',NULL,'Website Terms of Use (/permissions-and-copyright/): personal non-commercial use only; bans robots/spiders/automatic devices AND manual monitoring/copying without written consent. Partnership only.','RED_TOS','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.unitedyacht.com','United Yacht Sales','2026-11-25','allowed','no','https://www.unitedyacht.com/terms/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://www.captainsmarket.com','Brewer Yacht Sales (now Captain''s Market)','2026-11-25','allowed','no','https://www.captainsmarket.com/terms',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://bluewateryachtsales.com','Blue Water Yacht Sales','2026-11-25','allowed','no','https://bluewateryachtsales.com/terms-of-use',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://artisanboatworks.com','Artisan Boatworks','2026-11-25','allowed','no','https://artisanboatworks.com/terms-conditions/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://sandemanyachtcompany.co.uk','Sandeman Yacht Company','2026-11-25','allowed','no',NULL,'No terms links on site (SPA); privacy policy only; robots allows. Outside launch region (watchlist).','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.nestseekers.com','Nest Seekers (Nest Yachts)','2026-11-25','allowed','yes',NULL,NULL,'RED_MANUAL','Confirmed by Bernard 2026-11-25 (automated check)'),
  ('https://mainemaritime.edu','Maine Maritime Academy donations','2026-11-25','allowed','no','https://mainemaritime.edu/privacy-policy-terms-and-conditions/',NULL,'YELLOW_OK','Confirmed by Bernard 2026-11-25 (automated check)');

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('name','{hull}','text',NULL,false,'Hull name in effect during valid_period'),
  ('former_name','{hull}','text',NULL,true,'Earlier names (ex-)'),
  ('hull_no','{hull}','text',NULL,false,'Builder hull number'),
  ('hin','{hull}','text',NULL,false,'Hull Identification Number'),
  ('official_number','{hull}','text',NULL,false,'USCG/registry official number (Lloyd''s O.N.)'),
  ('sail_number','{hull}','text',NULL,true,'Sail number(s)'),
  ('mmsi','{hull}','text',NULL,false,'MMSI'),
  ('call_sign','{hull}','text',NULL,false,'Radio call sign'),
  ('build_type','{hull}','text',NULL,false,'one_off | semi_custom_series | production | production_customized'),
  ('year_built','{hull}','number',NULL,false,'Year built/completed'),
  ('launched_on','{hull}','date',NULL,false,'Launch date'),
  ('build_country','{hull,party}','text',NULL,false,'ISO country of the yard that built the hull'),
  ('build_area','{hull,party}','text',NULL,false,'State/province (for origin rank)'),
  ('rig','{hull,design}','text',NULL,false,'sloop | cutter | yawl | ketch | schooner | cat'),
  ('keel_type','{hull,design}','text',NULL,false,'fin | full | keel_centerboard | pure_centerboard | bulb | lifting'),
  ('hull_material','{hull,design}','text',NULL,false,'frp | wood_cold_molded | wood_plank | aluminum | steel | ...'),
  ('construction_detail','{hull}','text',NULL,true,'e.g. ''aramid-fiber infused'', ''SCRIMP vinylester'', ''carvel mahogany on oak'''),
  ('loa_ft','{hull,design}','number','ft',false,'Length overall'),
  ('lwl_ft','{hull,design}','number','ft',false,'Waterline length'),
  ('beam_ft','{hull,design}','number','ft',false,'Beam'),
  ('draft_min_ft','{hull,design}','number','ft',false,'Draft (board up / minimum)'),
  ('draft_max_ft','{hull,design}','number','ft',false,'Draft (board down / maximum)'),
  ('air_draft_ft','{hull,design}','number','ft',false,'Air draft / bridge clearance'),
  ('displacement_lb','{hull,design}','number','lb',false,'Displacement'),
  ('ballast_lb','{hull,design}','number','lb',false,'Ballast'),
  ('sail_area_sqft','{hull,design}','number','sq ft',false,'Sail area (basis in claim.basis/note)'),
  ('engine','{hull}','json',NULL,false,'{make, model, hp, fuel, year}'),
  ('engine_hours','{hull}','number','h',false,'Engine hours as of valid date (observation)'),
  ('fuel_gal','{hull,design}','number','gal',false,'Fuel capacity'),
  ('water_gal','{hull,design}','number','gal',false,'Water capacity'),
  ('staterooms','{hull,design}','number',NULL,false,'Staterooms'),
  ('heads','{hull,design}','number',NULL,false,'Heads'),
  ('berths','{hull,design}','number',NULL,false,'Berths'),
  ('home_port','{hull}','text',NULL,false,'Home port (region-level for privacy)'),
  ('owner_type','{hull}','text',NULL,false,'private | institution | charity | company | syndicate (no names)'),
  ('flag_state','{hull}','text',NULL,false,'ISO flag state'),
  ('duty_status','{hull}','text',NULL,false,'us_duty_paid | foreign_duty_unpaid | unknown'),
  ('admission_tier','{hull,design}','number',NULL,false,'Pedigree tier 1-3 (ADMISSION_STANDARD)'),
  ('admission_status','{hull,design}','text',NULL,false,'admitted | rejected | pending | banned | provenance_only'),
  ('build_quality_flag','{hull}','text',NULL,false,'pro-reputable | pro-defunct | pro-poor-reputation (decision 26)'),
  ('restoration_level','{hull}','text',NULL,false,'original_maintained | restored | rebuilt | replica (decision 28)'),
  ('condition_grade','{hull}','text',NULL,false,'Graded only on expert evidence for traditional wood (decision 28)'),
  ('hull_type_tag','{hull,design}','text',NULL,true,'e.g. motorsailer, spirit_of_tradition, centerboarder'),
  ('design_name','{design}','text',NULL,false,'Design/model name'),
  ('design_number','{design}','text',NULL,false,'Designer''s design number'),
  ('design_year','{design}','number',NULL,false,'Year designed'),
  ('mark','{design}','text',NULL,false,'Mark/version (Custom, Mk II, Mk III)'),
  ('hulls_built','{design}','number',NULL,false,'Number of hulls built'),
  ('brand','{design,party}','text',NULL,false,'Brand name (checked against ref.banned_brand)'),
  ('party_name','{party}','text',NULL,false,'Person or firm name in effect during valid_period'),
  ('party_kind','{party}','text',NULL,false,'person | firm'),
  ('alias','{party}','text',NULL,true,'Other names / spellings (W.I.B. = William I. B.)'),
  ('born_on','{party}','date',NULL,false,'Person: born'),
  ('died_on','{party}','date',NULL,false,'Person: died'),
  ('founded_on','{party}','date',NULL,false,'Firm: founded'),
  ('closed_on','{party}','date',NULL,false,'Firm: closed'),
  ('nationality','{party}','text',NULL,false,'Person nationality / firm country'),
  ('party_status','{party}','text',NULL,false,'active | defunct | absorbed | renamed | retired'),
  ('party_role','{party}','text',NULL,true,'naval_architect | builder | refit_yard | broker | brokerage | surveyor | sailmaker | spar_maker | museum | association'),
  ('website','{party}','text',NULL,false,'Website'),
  ('location','{party,listing}','text',NULL,false,'City/region'),
  ('licence','{party}','json',NULL,true,'{authority, number, valid_to} for brokers'),
  ('specialty','{party}','text',NULL,true,'e.g. classic wood, Swans, Hinckleys'),
  ('ask_price','{listing}','json',NULL,false,'{amount, currency} during valid_period (price history via periods)'),
  ('listing_status','{listing}','text',NULL,false,'active | pending | sold | withdrawn | not_for_sale'),
  ('sale_terms','{listing}','text',NULL,false,'standard | lease_to_own | auction'),
  ('restriction','{listing}','text',NULL,false,'e.g. not for sale/charter to US residents in US waters'),
  ('platform_listing_id','{listing}','text',NULL,true,'e.g. YATCO:272424, YouTube:<id>'),
  ('listing_url','{listing}','text',NULL,true,'Appearance URLs'),
  ('event_name','{regatta,event}','text',NULL,false,'Name'),
  ('event_date','{regatta,event}','date',NULL,false,'Date'),
  ('result','{event}','text',NULL,false,'Result/placing'),
  ('collection_id','{archive}','text',NULL,false,'Archive collection id, e.g. SP-Coll-041'),
  ('coverage','{archive}','text',NULL,false,'What the archive covers'),
  ('media_url','{media_asset}','text',NULL,false,'Link/embed URL (decision 16: link-only for third-party)'),
  ('rights','{media_asset}','text',NULL,false,'owned | licensed | owner_permission | link_only');
