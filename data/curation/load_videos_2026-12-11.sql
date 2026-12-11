-- Videos load, BJ Dec 11 2026 ("push this out"). Data only; tables from migrations 59 and 87.
-- Keeps what is already there (ON CONFLICT DO NOTHING). Lyman-Morse Fontaine 63 has two class labels: the video goes on both.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE v (et text, l text, u text, ch text, t text, s int) ON COMMIT DROP;
INSERT INTO v VALUES
 ('design', 'Cape Dory 36', 'https://www.youtube.com/watch?v=CgJVhEoyRMg', 'Integrity Yacht Sales', 'The Sea Trial of a Great Sailboat - Cape Dory 36', 1),
 ('design', 'Cape Dory 36', 'https://www.youtube.com/watch?v=Gh4dA4fHKm4', 'BoatFools Sailing', 'Six Boats. One Atlantic Dream. Why He Chose a Cape Dory 36.', 2),
 ('design', 'Intrepid 40', 'https://www.youtube.com/watch?v=_yJhiriJb7I', 'BoatFools Sailing', 'A RUGGED World Cruiser! Inside a $75000 Sailboat Tour. The Intrepid 40!', 1),
 ('design', 'Intrepid 40', 'https://www.youtube.com/watch?v=1jdk9t8yXOg', 'Yacht Hunters', '$88000 BEAUTIFUL SLOOP - Chuck Paine Intrepid 40 - EP81', 2),
 ('party', 'Chuck Paine', 'https://www.youtube.com/watch?v=1jdk9t8yXOg', 'Yacht Hunters', '$88000 BEAUTIFUL SLOOP - Chuck Paine Intrepid 40 - EP81', 1),
 ('design', 'Little Harbor 42', 'https://www.youtube.com/watch?v=hyo0dMuuCVE', 'Wellington Yachts', 'SOLD ~ Little Harbor 42 COURTSHIP', 1),
 ('design', 'Little Harbor 50', 'https://www.youtube.com/watch?v=tspQn9_1zW4', 'Wellington Yachts', '1986 Little Harbor 50 Endeavor | Ted Hood Masterpiece Tour', 1),
 ('design', 'Lyman-Morse Fontaine Custom 63 Pilothouse Sloop', 'https://www.youtube.com/watch?v=OPtzProNN2Y', 'Wellington Yachts', 'MYSTERY | 63'' Lyman-Morse Fontaine Custom Pilothouse Sloop (2001) – Complete Walkthrough', 1),
 ('design', 'Lyman Morse Fontaine Custom 63 Pilothouse Sloop', 'https://www.youtube.com/watch?v=OPtzProNN2Y', 'Wellington Yachts', 'MYSTERY | 63'' Lyman-Morse Fontaine Custom Pilothouse Sloop (2001) – Complete Walkthrough', 1),
 ('party', 'Lyman-Morse', 'https://www.youtube.com/watch?v=M0rfd0vN37o', 'Wellington Yachts', 'SOLD ~ WINDWALKER II Hood Lyman-Morse Custom 60', 1),
 ('party', 'Ted Hood Design Group', 'https://www.youtube.com/watch?v=M0rfd0vN37o', 'Wellington Yachts', 'SOLD ~ WINDWALKER II Hood Lyman-Morse Custom 60', 1),
 ('design', 'Hinckley Sou''wester 59', 'https://www.youtube.com/watch?v=NKPaCcwYsQc', 'Wellington Yachts', '2001 Hinckley Sou''wester 59 ZANETIA', 1),
 ('design', 'Hinckley Bermuda 40', 'https://www.youtube.com/watch?v=mjzsJIsYJFY', 'Yacht Hunters', 'Around the world in a Hinckley Bermuda 40!! Ep 7', 1),
 ('design', 'Hinckley Sou''wester 42', 'https://www.youtube.com/watch?v=vI3l6tegMns', 'Stonington Yacht Sales', 'Hinckley Sou’Wester 42 - MIRAGE', 1),
 ('design', 'Hinckley Sou''wester 42', 'https://www.youtube.com/watch?v=mqdl1LdiVCw', 'East Coast Yacht Sales', 'Hinckley Sou''wester 42 - East Coast Yacht Sales', 2),
 ('design', 'Hinckley Sou''wester 42 MKII', 'https://www.youtube.com/watch?v=TzyaVT5F_Vc', 'Hinckley Yachts', '1996 Hinckley Sou''wester 42 MKII Golden Eye | Full Walkthrough', 1),
 ('party', 'Shannon Yachts', 'https://www.youtube.com/watch?v=jMsmXTAozns', 'Yacht Hunters', 'A Sailing Addict Part 2 - A Conversation with legendary boat builder Walter Schulz - EP04', 6),
 ('design', 'Shannon 51', 'https://www.youtube.com/watch?v=0lbkCgtT7zg', 'Integrity Yacht Sales', 'Shannon 51 Interior Walkthrough', 1),
 ('party', 'Sabre Yachts', 'https://www.youtube.com/watch?v=LQuv9S8C8PY', 'Sabre Yachts', 'History of Sabre: Charlie & Roger Hewson', 1),
 ('party', 'Sabre Yachts', 'https://www.youtube.com/watch?v=zIsmfRLsSfo', 'Sabre Yachts', 'History of Sabre: Bentley Collins', 2),
 ('party', 'Sparkman & Stephens', 'https://www.youtube.com/watch?v=QqfXE5rYYpM', 'Grabau International', '1969 Sangermani S&S 56 Patrician Tiger', 1);
SELECT v.l AS not_found FROM v WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = v.et AND e.label = v.l AND e.merged_into IS NULL);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, v.u, v.ch, v.t, v.s FROM v JOIN core.entity e ON e.entity_type = v.et AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT h.id::uuid, h.u, h.ch, h.t, NULL, h.n FROM (VALUES
 ('b9e11691-44b1-4c55-a369-22ee55a9fd7b', 'https://www.youtube.com/watch?v=OPtzProNN2Y', 'Wellington Yachts', 'MYSTERY | 63'' Lyman-Morse Fontaine Custom Pilothouse Sloop (2001) – Complete Walkthrough', 'USCG: Lyman Morse 2001 63.7 ft (matches the video)'),
 ('bc184738-2adc-49ab-a8f8-6654d03803cd', 'https://www.youtube.com/watch?v=TzyaVT5F_Vc', 'Hinckley Yachts', '1996 Hinckley Sou''wester 42 MKII Golden Eye | Full Walkthrough', 'USCG: Hinckley 1996 42.9 ft (matches the video)')
) h(id, u, ch, t, n) WHERE EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = h.id::uuid AND e.merged_into IS NULL)
ON CONFLICT (hull_id, url) DO NOTHING;
SELECT (SELECT count(*) FROM gold.entity_video) AS entity_videos, (SELECT count(*) FROM gold.hull_video) AS hull_videos;
COMMIT;
