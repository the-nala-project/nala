-- The Nala Project: migration 49 — "This is my boat" + the boat's MMSI (BJ Dec 1 2026, AIS step 1; BACKLOG "Where is she?").
-- An owner says which hull is theirs (member.owned_boat, migration 34, verification 'owner_says') and may give her MMSI,
-- the 9-digit AIS / DSC radio identity. We hold no MMSIs otherwise: USCG documentation doesn't carry them.
-- The MMSI is shown only to the member who entered it. Step 2 (a later release) uses it for her NOAA AIS history; whether
-- positions are public is decided there (AIS is broadcast publicly). The owner's identity is never shown next to a position.
ALTER TABLE member.owned_boat
    ADD COLUMN mmsi        text CHECK (mmsi ~ '^[2-7][0-9]{8}$'),   -- ship stations: MID 201-775, then 6 digits
    ADD COLUMN mmsi_set_at timestamptz;
CREATE INDEX owned_boat_mmsi ON member.owned_boat (mmsi) WHERE mmsi IS NOT NULL;
