-- Batch 3 of BJ's Dec 11 2026 video lists: Alden, Tartan and Little Harbor classes and videos.
-- Titles from YouTube oEmbed. USCG build year rules matches. Held back (see videos_pending.md):
-- 6sbsN1m1SF4 on Alden 50 (it is Verissimo, Alden 63), Alden 44 "Tumbler" (2001, 2000-on question),
-- Alden Caravelle 42 class (Bounding Home is a Hinckley Sou'wester 42 per USCG + archive).
-- Rerunnable: every insert skips what is already there.
\set ON_ERROR_STOP on
BEGIN;

-- 1. new classes
CREATE TEMP TABLE nc(l text, vt text, dn text, br text, builder text, designer text);
INSERT INTO nc VALUES
  ('Alden 45', 'sail', 'Alden 45', 'Alden', NULL, 'John G. Alden'),
  ('Alden 50', 'sail', 'Alden 50', 'Alden', NULL, 'John G. Alden'),
  ('Alden 54', 'sail', 'Alden 54', 'Alden', NULL, 'John G. Alden'),
  ('Alden 56', 'power', 'Alden 56', 'Alden', NULL, 'C. Raymond Hunt Associates'),
  ('Alden 58', 'sail', 'Alden 58', 'Alden', NULL, 'John G. Alden'),
  ('Alden 64', 'sail', 'Alden 64', 'Alden', NULL, 'John G. Alden'),
  ('Tartan 37', 'sail', 'Tartan 37', 'Tartan', 'Tartan Marine', 'Sparkman & Stephens'),
  ('Tartan 40', 'sail', 'Tartan 40', 'Tartan', 'Tartan Marine', NULL),
  ('Little Harbor 44', 'sail', 'Little Harbor 44', 'Little Harbor', 'Little Harbor', 'Ted Hood Design Group'),
  ('Little Harbor 58', 'sail', 'Little Harbor 58', 'Little Harbor', 'Little Harbor', 'Ted Hood Design Group');

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', nc.l, 'curator:bj' FROM nc
WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND lower(e.label) = lower(nc.l) AND e.merged_into IS NULL);

CREATE TEMP TABLE ent AS
SELECT DISTINCT ON (entity_type, label) entity_type, label AS k, entity_id FROM core.entity
 WHERE merged_into IS NULL AND entity_type IN ('design', 'party') AND label IN
  (SELECT l FROM nc UNION SELECT builder FROM nc UNION SELECT designer FROM nc UNION VALUES
   ('Alden Palmer Johnson 78'), ('Little Harbor 50'), ('Little Harbor 53'), ('Little Harbor 54'), ('Little Harbor 60'), ('Little Harbor 75'))
 ORDER BY entity_type, label, entity_id;
SELECT entity_type, k FROM ent ORDER BY 1, 2;

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT ent.entity_id, f.a, to_jsonb(f.v), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ video list Dec 11 2026', now()
  FROM nc JOIN ent ON ent.entity_type = 'design' AND ent.k = nc.l
  CROSS JOIN LATERAL (VALUES ('vessel_type', nc.vt), ('design_name', nc.dn), ('brand', nc.br)) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = ent.entity_id AND c.attribute = f.a AND c.recorded_to IS NULL AND c.status <> 'rejected');

INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT x.f, x.t, x.r, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ video list Dec 11 2026'
  FROM (SELECT d.entity_id f, p.entity_id t, 'built_by' r FROM nc JOIN ent d ON d.entity_type = 'design' AND d.k = nc.l JOIN ent p ON p.entity_type = 'party' AND p.k = nc.builder
        UNION ALL
        SELECT p.entity_id, d.entity_id, 'designed' FROM nc JOIN ent d ON d.entity_type = 'design' AND d.k = nc.l JOIN ent p ON p.entity_type = 'party' AND p.k = nc.designer) x
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.r AND r.recorded_to IS NULL AND r.status <> 'rejected');

-- 2. class and designer videos
CREATE TEMP TABLE v(l text, et text, id text, ch text, t text, s int);
INSERT INTO v VALUES
  ('Alden 50', 'design', 'VQ5DM7IunQw', 'Information Account', 'Alden 50', 1),
  ('Alden 50', 'design', 'KI2cKXR4Swk', 'Brewer Yacht Sales', 'Brewer Yacht Sales Presents: 1985 Alden 50'' CB', 2),
  ('Alden 58', 'design', 'lKqx817mZp0', 'Yacht Hunters', '$139,500 GORGEOUS ALDEN CLASSIC!! 58'' Ketch sailboat for sale #sailboatsforsale #sailboattour', 1),
  ('Alden Palmer Johnson 78', 'design', 'F6mLkjIIQEo', 'Yacht Hunters', '$695,000 BREATHTAKING BLUEWATER SAILBOAT - Alden Palmer Johnson 78 - EP102 #sailboattour', 1),
  ('Alden 54', 'design', 'w9oo85ROleg', 'Wellington Yachts', 'Alden 54 Center Cockpit Hard Dodger, MITHRANDIR', 1),
  ('John G. Alden', 'party', 'MB9E8jcVW9c', 'BoatFools Sailing', 'The NICEST Sailboat We''ve Ever Seen! A 1973 Custom Alden Ketch at $159k! [[SOLD]]', 1),
  ('Alden 45', 'design', 's_Nr7XjsY7U', 'East Coast Yacht Sales', 'Alden 45 SOLD by Ben Knowles from East Coast Yacht Sales', 1),
  ('Alden 56', 'design', 'tBFhN8_vSB8', 'East Coast Yacht Sales', '1998 Alden Yachts 56 For Sale [SOLD] - Walkthrough', 1),
  ('Alden 64', 'design', 'tHHyJVSpdsg', 'Flagstaff Marine', 'Alden 64 Cutter ‘Nirvana I’ For Sale With Flagstaff Marine', 1),
  ('Tartan 37', 'design', 'flm5dwsXv_4', 'Kevin Barber', '1981 Tartan 37 For Sale Pensacola FL- SOLD!', 1),
  ('Tartan 37', 'design', 'MPpXTmXOVmg', 'Little Yacht Sales', 'SOLD!!! 1982 Tartan 37 Sailboat for sale at Little Yacht Sales, Kemah Texas', 2),
  ('Tartan 40', 'design', 'NBzN5ZCSc7Y', 'Garnock Reviews', '[Sold] - $118,500 - (1988) Tartan 40 Sailing Yacht For Sale', 1),
  ('Tartan 40', 'design', 'ZIx-vE5hEXk', 'Curtis Stokes & Associates', 'Sailboat for sale- PRIDE 1985 Tartan 40', 2),
  ('Tartan 40', 'design', 'IC3DLBQ-9Bo', 'Edwards Yacht Sales', '1986 40'' Tartan T-40 for sale by Edwards Yacht Sales', 3),
  ('Little Harbor 44', 'design', 'TnsWmBaAAqY', 'Stonington Yacht Sales', '1984 Little Harbor 44 - "SURPRISE" SOLD!', 1),
  ('Little Harbor 60', 'design', 'kgbPCQr_xDM', 'Wellington Yachts', '1994 Little Harbor 60 Sailboat Walkthrough | BEAU GESTE (2025 Refit)', 1),
  ('Little Harbor 50', 'design', '7GSKH1BrlNg', 'EZIYACHT - Helping You to Buy and Sell Boats', 'LITTLE HARBOR 50 - Ted Hood - Timeless Elegance ''Ishara''', 2),
  ('Little Harbor 53', 'design', 'e26SnB_HFy8', 'Wellington Yachts', 'ZEPHYR, Little Harbor 53', 1),
  ('Little Harbor 53', 'design', 'XZWvreyDfDI', 'L Marine Group', 'NEW LOCATION IN VENICE- LITTLE HARBOUR 53 |  Elle Marine Group SY Brokerage Division', 2),
  ('Little Harbor 75', 'design', 'vp0OtSSvd3s', 'Wellington Yachts', 'Little Harbor 75, KAHUNA', 1),
  ('Little Harbor 54', 'design', 'x4oBIC6iZvE', 'Wellington Yachts', 'LA DIFFERENCE, Little Harbor 54', 1),
  ('Little Harbor 58', 'design', 'MYuxjSqPIcs', 'All Florida Yacht Sales', '1989 Little Harbor 58 Sloop', 1);

SELECT v.l AS not_found FROM v WHERE NOT EXISTS (SELECT 1 FROM ent WHERE ent.entity_type = v.et AND ent.k = v.l);

INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT ent.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, v.s
  FROM v JOIN ent ON ent.entity_type = v.et AND ent.k = v.l
ON CONFLICT (entity_id, url) DO NOTHING;

-- 3. boat videos (archive hull, name + year + size match USCG / the title)
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT h.id::uuid, h.u, h.ch, h.t, NULL, h.n FROM (VALUES
 ('e9de555c-a02a-47da-8722-f341a39ceb65', 'https://www.youtube.com/watch?v=kgbPCQr_xDM', 'Wellington Yachts', '1994 Little Harbor 60 Sailboat Walkthrough | BEAU GESTE (2025 Refit)', 'Archive: Little Harbor 60, 1994, 60 ft (matches the video)'),
 ('34411d7f-121b-4c12-8266-8e7deb98d654', 'https://www.youtube.com/watch?v=nq7gkfpbAjw', 'East Coast Yacht Sales', 'Alden Caravelle 42 [SOLD] - Walkthrough', 'USCG 971201: Hinckley 1991, 42.8 ft; video calls her an Alden Caravelle 42')
) h(id, u, ch, t, n)
WHERE EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = h.id::uuid)
ON CONFLICT (hull_id, url) DO NOTHING;

SELECT (SELECT count(*) FROM gold.entity_video) AS entity_videos, (SELECT count(*) FROM gold.hull_video) AS hull_videos;
COMMIT;
