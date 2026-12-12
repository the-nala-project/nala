-- STAGED for the next release (BJ Dec 12 2026: "stage these up next release"). NOT RUN. Needs BJ's word, then mutate.sh.
-- Only the videos whose class page already exists on live. The rest wait in videos_next_release_2026-12-12.md.
-- Titles and channels from YouTube oEmbed. Keeps what is already there (ON CONFLICT DO NOTHING). Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE v (l text, id text, ch text, t text, s int) ON COMMIT DROP;
INSERT INTO v VALUES
 ('Morris 36', 'X3fi7gyaLqo', 'Yacht Hunters', 'Coastal Cruising Sailboat for Sale - Excellence in Sailboat Design & Craftsmanship EP25', 1),
 ('Hinckley Sou''wester 51', 'BCDK8Zgxfxw', 'Berthon International', '[OFF MARKET] Hinckley Sou''wester 51 Competition (MOMENTUM), with Sue Grant - Berthon International', 1),
 ('Tartan 37', 'RolkNomfZsw', 'David Walters Yachts', '1980 Tartan 37 | SPIRIT II - Classic S&S Cruiser Repowered with 2022 Beta 38', 3),
 ('Tartan 37', 'keuqKskEFgE', 'Martin Bird and Associates', '1982 Tartan 37 for sale Annapolis Maryland - Always Sumthing', 4),
 ('Block Island 40', '9OM1SRksgsw', 'Yacht Hunters', '$88K - Classic Sailboat for sale - Tripp Block Island 40 | EP37 #sailboatreview', 1),
 ('Shannon 43', 'D9BUPOiDYL4', 'IVT Yacht Sales, Inc Yacht Dealer & Consultant', '1985 Shannon 43 Offshore Cruising Classic Cutter Sailboat for sale by Ian Van Tuyl yacht broker', 2);
DO $$ BEGIN   -- every class must be there exactly once, or nothing loads
  IF EXISTS (SELECT 1 FROM (SELECT DISTINCT l FROM v) x WHERE (SELECT count(*) FROM core.entity e
      WHERE e.entity_type = 'design' AND e.label = x.l AND e.merged_into IS NULL) <> 1) THEN RAISE EXCEPTION 'a class is missing or doubled'; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, v.s
  FROM v JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
SELECT e.label || ': ' || count(*) || ' class videos' FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label IN (SELECT l FROM v) GROUP BY e.label ORDER BY 1;
COMMIT;
