-- The Nala Project: migration 50 — AIS vessel list from NOAA Marine Cadastre (BJ Dec 1 2026: AIS/MMSI is public and a priority).
-- Source: https://coast.noaa.gov/htdata/CMSP/AISDataHandler/<year>/AIS_<date>.zip (public domain, US waters, one file per day).
-- infra/envs/live/load_ais.sh boils each day's ~7M position reports down to ONE row per MMSI: what the boat's own AIS set
-- says about her (name, call sign, length, width, draft, as typed in by her owner or installer) and where she was last seen.
-- The loader then proposes, for the hulls it matches (call sign, or a unique name + length), her MMSI and the beam / draft
-- we do not have yet, as 'proposed' claims (asserted_by 'ais:...'). BJ accepts them on the console's AIS tab.
CREATE TABLE bronze.ais_vessel (
    mmsi          text PRIMARY KEY CHECK (mmsi ~ '^[0-9]{9}$'),
    vessel_name   text,
    call_sign     text,
    imo           text,
    vessel_type   int,            -- AIS ship type: 36 sailing, 37 pleasure craft
    length_m      numeric,
    width_m       numeric,
    draft_m       numeric,
    transceiver   text,           -- A (commercial-grade) or B (most yachts)
    days_seen     int  NOT NULL,
    first_seen    timestamptz,
    last_seen     timestamptz,
    last_lat      numeric,
    last_lon      numeric,
    files         text NOT NULL   -- which NOAA day files she was seen in
);
CREATE INDEX ais_vessel_call_sign ON bronze.ais_vessel (upper(call_sign)) WHERE call_sign IS NOT NULL;
CREATE INDEX ais_vessel_name ON bronze.ais_vessel (upper(regexp_replace(vessel_name, '[^A-Za-z0-9]', '', 'g')));
