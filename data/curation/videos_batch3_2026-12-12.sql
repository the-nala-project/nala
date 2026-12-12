-- STAGED, NOT RUN (BJ Dec 12 2026: "another data load, parse this"). Needs BJ's word, then mutate.sh.
-- Only videos whose class or builder is already on file; the rest wait in videos_batch3_2026-12-12.md.
-- Titles and channels from YouTube oEmbed. Adds only (ON CONFLICT DO NOTHING). Rerunnable. Any missing label stops everything.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE v (et text, l text, id text, ch text, t text, s int) ON COMMIT DROP;
INSERT INTO v VALUES
 ('design', 'Tartan 37', 'DMJptbmyWos', 'Soulianis', 'WE BUY A TARTAN 37 SAILBOAT | Sailing Soulianis - Ep. 6', 1),
 ('design', 'Tartan 37', 'e-lWsUae_DU', 'The Great Escape', 'SAILING to Our Favorite ISLAND on the Chesapeake on Our Tartan 37 || TGE Ep. 14', 2),
 ('design', 'Tartan 37', 'g_Nye7ygIAc', 'Azure Yacht Group', '1987 Tartan 37 “Cloudburst” | Classic Sparkman & Stephens Cruiser | Walkthrough Tour', 3),
 ('design', 'Tartan 37', 'F1BZ3n5wx8c', 'K W', 'Part 2 - Tartan 37 Coming off the Rocks', 4),
 ('design', 'Tartan 37', 'GADThVeo7pU', 'Robert Salato', '1981 Tartan 37', 5),
 ('design', 'Tartan 37', 'sQp5uKq0DaE', 'TankNeverFull', '2) Tartan 37 Quick Tour', 6),
 ('design', 'Nautor Swan 57', 'ZJ9-yJIw9sM', 'Sails of Mahana', 'Sailing 60 knots wind on a swan 57 -FLYER-', 1),
 ('party', 'Nautor''s Swan', 'ZJ9-yJIw9sM', 'Sails of Mahana', 'Sailing 60 knots wind on a swan 57 -FLYER-', 1),
 ('party', 'Morris Yachts', '1hlyjyMaXQY', 'MorrisYachts', 'The Morris Difference: An International Buyer''s Perspective', 1),
 ('party', 'Morris Yachts', 'KCUoRV_AY0c', 'MorrisYachts', 'Morris Yachts', 2),
 ('party', 'Morris Yachts', 'qT9JJK1QNu8', 'sunbrella', 'Perspective New England: Choosing Marine Upholstery for an M36 Daysailer', 3),
 ('party', 'Morris Yachts', '7XR4QGVQXiI', 'Cruising World', 'Morris M42', 4),
 ('design', 'Morris M42', 'KCUoRV_AY0c', 'MorrisYachts', 'Morris Yachts', 1),
 ('design', 'Morris M42', 'xbjCRDGJ95c', 'Margaret Beaulieu', 'Morris Yachts 42 Alacrity tour', 2),
 ('design', 'Morris M42', 'Ecyponrb03U', 'Nick Deuyour', 'SOLD | 2006 Morris M42 | $490,000', 3),
 ('design', 'Morris M36', 'eHWdBf42gV4', 'East Coast Yacht Sales', '2008 Morris M36 For Sale [SOLD] - Walkthrough Tour', 1),
 ('design', 'Morris M36', 'XSZm9lsoUVg', 'Yachting Monthly', 'Morris 36 preview by Yachting Monthy', 2),
 ('design', 'Morris M36', '_6Ntn32aYfs', 'Tait Yachts', '2005 Morris 36 daysailer "Gone With The Wind" walk-thru', 3),
 ('design', 'Morris Linda', 'bTO9u56ByHM', 'East Coast Yacht Sales', 'Morris Linda 28 - SOLD by Andrew Porter with East Coast Yacht Sales', 1),
 ('design', 'Morris Linda', 'XysYoYMu_7Q', 'East Coast Yacht Sales', 'Morris Yachts 28 Linda - SOLD by East Coast Yacht Sales', 2),
 ('design', 'Cape Dory 36', '8vwMaf_Lsl0', 'Martin Bird and Associates', '1984 Cape Dory 36 Cutter **SOLD** Annapolis Maryland - Phoenix', 1),
 ('design', 'Gozzard 37A', '574dOdHQyzE', 'Once Upon A Sailboat', 'Gozzard 37a leaving Washington NC', 1),
 ('design', 'Gozzard 37A (2000 on)', 'ac9lN2MFGL4', 'Passport Yachts', '2001 Gozzard 37 Riparian', 1),
 ('design', 'Gozzard 41', 'mEsVOhc_xkc', 'East Coast Yacht Sales', 'Gozzard 41 Sold by Ben Knowles from East Coast Yacht Sales', 1),
 ('design', 'Gozzard 41', 'SSDy7WiPkcI', 'gozzardyachts', 'Gozzard 41.mov', 2),
 ('party', 'Gozzard Yachts', 'SSDy7WiPkcI', 'gozzardyachts', 'Gozzard 41.mov', 1),
 ('design', 'Gozzard 44', '4nuJsYrnQBM', 'Integrity Yacht Sales', '1997 Gozzard 44 For Sale', 1),
 ('design', 'Gozzard 44', 'LfzrIHLcIT8', 'Rich Adventures Done Right', 'Sailing Adagio Gozzard 44 Ep 2', 2),
 ('design', 'Gozzard 44', '_kw6toVX2ks', 'walczakyacht', 'Gozzard 44 Anam Cara interior walk through 2025', 3),
 ('design', 'Gozzard 44', 'hhl8Bzdbu3A', 'RCR YACHTS Dave Regent', '1996 Gozzard 44 MKI Aft Cabin', 4),
 ('design', 'Gozzard 44', 'oNskNOLVLCI', 'gozzardyachts', 'Gozzard 44 MKII Ketch', 5),
 ('design', 'Gozzard 44', 'PymozsX32UA', 'Integrity Yacht Sales', 'Gozzard 44 Center Cockpit Walkthrough', 6),
 ('party', 'Little Harbor', 'lQr1EcJMLdQ', 'Be The Captain', 'They Built This Boat Too Well', 1),
 ('design', 'Little Harbor 37', '93FqquW1VIE', 'Capt Brad  Wright sells boats', '1965 Little Harbor 37 ELIZABETH For Sale - Ted Hood Classic - Yanmar Diesel - Illinois | $35,000', 1),
 ('design', 'Little Harbor 38', 'E653MpzdCD4', 'East Coast Yacht Sales', 'Little Harbor 38- SOLD', 1),
 ('design', 'Little Harbor 46', 'R9wRN0-E7xQ', 'Williams & Smithells Ltd - International Yacht Brokers', 'Little Harbor 46 - Williams & Smithells International', 1),
 ('design', 'Little Harbor 46', 'YWTH3CY3_4M', 'Wellington Yachts', 'SOLD: Little Harbor 46 ~ ROCINANTE walkthrough video, WYP', 2),
 ('design', 'Little Harbor 51 Pilothouse', 'YxhX4F2h4cc', 'East Coast Yacht Sales', 'Ted Hood Designed Bluewater Cruiser For Sale [SOLD]  | 1996 Little Harbor 51 Pilothouse', 1),
 ('design', 'Little Harbor 53', 'tfkF9hLuEfE', 'Wellington Yachts', 'For Sale: Little Harbor 53 ''BRISE DE MER'' – Luxury Ted Hood Sailboat Tour', 1),
 ('design', 'Little Harbor 53', 'SND3RWbijSA', 'David Walters Yachts', '1988 Little Harbor 53 | BLUE STAR - Walkthrough + Yacht Tour [SOLD]', 2),
 ('party', 'Tartan Marine', 'RrDZc8TShJg', 'The Sailing Channel', '"Tartan vs Island Packet"', 1),
 ('party', 'Tartan Marine', 'TMT1L901NGM', 'The Sailing Channel', '"How Tartan Yachts Saved Our Dream"', 2),
 ('party', 'Tartan Marine', 'gtFiEp5pTQE', 'Archer Avelin', '1986 Tartan 37 C', 3),
 ('design', 'Hylas 49', 'J-Vxf-t4Mq4', 'East Coast Yacht Sales', 'Hylas 49 SOLD by Ben Knowles from East Coast Yacht Sales', 1),
 ('design', 'Hylas 49 (2000 on)', '6llcEyQOzKE', 'David Walters Yachts', '2014 Hylas 49 | FLUENSEA [SOLD]', 1),
 ('design', 'Hylas 54', 'BmN3ztanyNg', 'David Walters Yachts', '2009 Hylas 54 | MOJO - Fully Refit & Modern Bluewater Cruiser [SOLD]', 1),
 ('design', 'Hylas 54', '9LhQeEO23cw', 'Rich Hoyer', 'Hylas 54 Close Hauled To Miami in 25 Knots Wind', 2),
 ('design', 'Sabre 38', 'ksYrB1N8e3A', 'Rich Hoyer', 'Sabre 38 MKII Close Hauled', 1),
 ('party', 'Sabre Yachts', 'sqkBDaVRxGE', 'Sabre Yachts', 'History of Sabre: Lynn Beaudoin', 1),
 ('party', 'Sabre Yachts', 'akFOQvjXg5I', 'Sabre Yachts', 'History of Sabre: Glenn Campbell', 2),
 ('design', 'Hinckley Sou''wester 51', 'uv96VO0FVw4', 'Berthon International', '[OFF MARKET] Nice to Meet You - Owner of Sou''wester 51 Competition (MOMENTUM). With Sue Grant', 1),
 ('party', 'Lyman-Morse', 'WvqQq1RKncs', 'lymanmorse', 'SY Anna, a 65’ Cold-Molded Duet of Design and Technology', 1),
 ('party', 'Stephens Waring Yacht Design', 'u0ll7s88R_8', 'lymanmorse', 'STEPHENS WARING YACHT DESIGN PROMO VIDEO', 1),
 ('design', 'Shannon 38', 'GkMRwfaneGU', 'Integrity Yacht Sales', 'S/V Annabelle, 1978 Shannon 38 Ketch For Sale (SOLD!)', 1),
 ('design', 'Shannon 38', 'uDrt92ukcQ4', 'Cardinal Rule Marketing Ltd', '⛵ "SMITTEN" - 1978 SHANNON 38 KETCH - READY FOR ADVENTURE! ⛵', 2),
 ('design', 'Shannon 38', 'btBqLrJufnI', 'Sailing with Coco', '1979 Shannon 38 blue water sailboat tour @sailarmandina', 3),
 ('design', 'Shannon 52', 'NlRZz33TLVg', 'boattalkonline', 'SHANNON 52 RDP..IT''S ALL ABOUT "GETTING THERE"', 1),
 ('design', 'Shannon 52', 'nbUZDeMZSqA', 'David Walters Yachts', '2010 Shannon 52 RDP | ROAM - Rare Pilothouse Bluewater Cruiser with Twin Diesels', 2);
CREATE TEMP TABLE h (l text, id text, ch text, t text) ON COMMIT DROP;
INSERT INTO h VALUES
 ('WONDER (Morris Linda 1988) [USCG 933612]', 'XysYoYMu_7Q', 'East Coast Yacht Sales', 'Morris Yachts 28 Linda - SOLD by East Coast Yacht Sales'),
 ('Gone with the Wind (Morris M36 2005) [Hinckley 10318161]', '_6Ntn32aYfs', 'Tait Yachts', '2005 Morris 36 daysailer "Gone With The Wind" walk-thru'),
 ('Elizabeth (Little Harbor 37 1965) [Curtis Stokes 2861522]', '93FqquW1VIE', 'Capt Brad  Wright sells boats', '1965 Little Harbor 37 ELIZABETH For Sale - Ted Hood Classic - Yanmar Diesel - Illinois | $35,000'),
 ('ROCINANTE (Little Harbor 46 1990) [USCG 973171]', 'YWTH3CY3_4M', 'Wellington Yachts', 'SOLD: Little Harbor 46 ~ ROCINANTE walkthrough video, WYP'),
 ('BRISE DE MER (Little Harbor 53 1987) [Wellington 1987-little-harbor-53]', 'tfkF9hLuEfE', 'Wellington Yachts', 'For Sale: Little Harbor 53 ''BRISE DE MER'' – Luxury Ted Hood Sailboat Tour'),
 ('BLUE STAR (Little Harbor 53 1988) [USCG 942199]', 'SND3RWbijSA', 'David Walters Yachts', '1988 Little Harbor 53 | BLUE STAR - Walkthrough + Yacht Tour [SOLD]'),
 ('Belle Bateau (Gozzard 44 1997) [Curtis Stokes 2840532]', '4nuJsYrnQBM', 'Integrity Yacht Sales', '1997 Gozzard 44 For Sale'),
 ('MOMENTUM (Hinckley Sou''wester 51 1993) [USCG 991955]', 'uv96VO0FVw4', 'Berthon International', '[OFF MARKET] Nice to Meet You - Owner of Sou''wester 51 Competition (MOMENTUM). With Sue Grant'),
 ('ANNABELLE (Shannon 38 1978) [USCG 607772]', 'GkMRwfaneGU', 'Integrity Yacht Sales', 'S/V Annabelle, 1978 Shannon 38 Ketch For Sale (SOLD!)'),
 ('ARMANDINA (Shannon 38 1979) [USCG 615930]', 'btBqLrJufnI', 'Sailing with Coco', '1979 Shannon 38 blue water sailboat tour @sailarmandina'),
 ('Roam (Shannon 52 2010) [Curtis Stokes 2853339]', 'nbUZDeMZSqA', 'David Walters Yachts', '2010 Shannon 52 RDP | ROAM - Rare Pilothouse Bluewater Cruiser with Twin Diesels');
DO $$ DECLARE bad text; BEGIN   -- every page must be there exactly once, or nothing loads
  SELECT string_agg(x.l, '; ') INTO bad FROM (SELECT DISTINCT et, l FROM v UNION SELECT 'hull', l FROM h) x
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = x.et AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t,
       v.s + coalesce((SELECT max(o.sort) FROM gold.entity_video o WHERE o.entity_id = e.entity_id), 0)
  FROM v JOIN core.entity e ON e.entity_type = v.et AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || h.id, h.ch, h.t, 'boat name and class from BJ''s list, Dec 12 2026, matched to the boat on file'
  FROM h JOIN core.entity e ON e.entity_type = 'hull' AND e.label = h.l AND e.merged_into IS NULL
ON CONFLICT (hull_id, url) DO NOTHING;
SELECT e.label || ': ' || count(*) || ' videos' FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.merged_into IS NULL AND (e.entity_type, e.label) IN (SELECT et, l FROM v) GROUP BY e.label ORDER BY 1;
SELECT 'boats with a video from this list: ' || count(*) FROM gold.hull_video hv JOIN h ON hv.url = 'https://www.youtube.com/watch?v=' || h.id;
COMMIT;
