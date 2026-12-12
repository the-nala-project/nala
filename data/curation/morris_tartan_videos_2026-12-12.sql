-- Morris videos (BJ Dec 12 2026): the yard's own films on the Morris Yachts builder page; the Morris 38 class gets the
-- EVENTIDE tour (USCG 999782, proven Morris 38) as its class video. Tartan Marine builder page: the yard's own film
-- (W9P2GE7ev8Y; 11pxm0Y1apE is the same film, not loaded) and three pieces on the brand. Held (videos_pending.md):
-- 92HUthN4HMo 'Tartan 37 Walkthrough' (S&S 37 or 3700 not shown), Short qg6MUQQrwy8 (a listing). Titles from YouTube oEmbed. Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, v.s
  FROM (VALUES ('party', 'Morris Yachts', 'Xw4ttlU8gcQ', 'MorrisYachts', 'Morris Yachts Production', 1),
               ('party', 'Morris Yachts', 'mLodJXEq43Q', 'MorrisYachts', 'Morris Yachts Owners at the Vineyard Cup', 2),
               ('design', 'Morris 38', 'sOPG6UuKzrQ', 'East Coast Yacht Sales', 'Morris Yachts 38 SOLD by Ben Knowles from East Coast Yacht Sales', 1),
               ('party', 'Tartan Marine', 'W9P2GE7ev8Y', 'Tartan Yachts', 'Made in the USA | Back to What Matters | Tartan Yachts', 1),
               ('party', 'Tartan Marine', 'vKA7HrxLxXw', 'Seattle Yachts', 'The Story Behind The Quality Of Tartan Yachts (Sailboats)', 2),
               ('party', 'Tartan Marine', 'zA5xlRp2WbM', 'Practical Sailor', 'Tartan Yachts and the Catalina Fallout: How One Brand Survived', 3),
               ('party', 'Tartan Marine', 'm2gcraNHSrY', 'Practical Sailor', 'Why Are Tartans So Expensive? Inside the Tartan 3700', 4)) v(et, l, id, ch, t, s)
  JOIN LATERAL (SELECT entity_id FROM core.entity WHERE entity_type = v.et AND label = v.l AND merged_into IS NULL ORDER BY entity_id LIMIT 1) e ON true
ON CONFLICT (entity_id, url) DO NOTHING;
SELECT e.label || ': ' || count(*) || ' videos' FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.label IN ('Morris Yachts', 'Morris 38', 'Tartan Marine') AND e.merged_into IS NULL GROUP BY e.label ORDER BY 1;
COMMIT;
