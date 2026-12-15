-- STAGED (BJ Dec 15 2026: "yes load em all"). Run via mutate.sh AFTER release 3 finishes.
-- Class pages only. Titles and channels from YouTube oEmbed. Adds only. Rerunnable. Any missing class stops everything.
-- Note: FvTZyN9k1S0 sat under Swan 41 in BJ's note but its title is a Tartan 37 Yanmar install, so it goes on Tartan 37.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE v (l text, id text, ch text, t text, s int) ON COMMIT DROP;
INSERT INTO v VALUES
 ('Shannon 43', '8iGg2p0v2ns', 'The Brokerage', 'Shannon 43 - Tammie Norrie - Video Walkthrough with Scott Woodruff, CPYB', 1),
 ('Nautor Swan 41', 'QAiu1pDblUE', 'Hutting Yachts', 'Swan 41 Refit: The Final Result - Ready Rolex Swan Clup 2026', 1),
 ('Hinckley 38', '5k3WEVFoVEE', 'Charlotte Kinkade', 'Hinckley 38 Sailboat ''Annie'' Walkthru Tour - SOLD / built by Hinckley Yachts - Listed by Charlotte', 1),
 ('Tartan 37', 'HCLiQPDATBQ', 'Pop Yachts', '[SOLD] Used 1978 Tartan 37 in Green Cove Springs, Florida', 1),
 ('Tartan 37', 'sBncl7pl39c', 'Sunshine Cruising Yachts', '1980 Tartan 37 "Lark" for Sale in Palm Coast, FL', 2),
 ('Tartan 37', 'FvTZyN9k1S0', 'Fun On Holiday Sailing', 'New Yanmar Diesel Install in a Tartan 37 in St Maarten during Coronavirus S4Ep16', 3);
DO $$ DECLARE bad text; BEGIN
  SELECT string_agg(x.l, '; ') INTO bad FROM (SELECT DISTINCT l FROM v) x
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = 'design' AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t,
       v.s + coalesce((SELECT max(o.sort) FROM gold.entity_video o WHERE o.entity_id = e.entity_id), 0)
  FROM v JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
SELECT e.label || ': ' || count(*) || ' videos' FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.merged_into IS NULL AND e.entity_type = 'design' AND e.label IN (SELECT l FROM v) GROUP BY e.label ORDER BY 1;
COMMIT;
