-- The Nala Project: migration 36 — the Bermuda 40's designer, with a cited source (BJ Nov 27, 2026: "it is bill tripp junior", "go with that").
-- Listings say only "Bill Tripp", which is ambiguous (Bill Tripp Jr. and his son Bill Tripp III both designed yachts), so the
-- loader never linked it (decision 47: never guess). The 1959 Bermuda 40 is Jr.'s: Lloyd's Register of Yachts 1980 lists the
-- Bermuda 40 OLINA II (1969, Henry R. Hinckley & Co., Southwest Harbor) with designer "William H. Tripp, Jr."
-- Facts only from the scan (archive.org, CC BY-NC-SA); no owner names taken.

-- 1. the source
INSERT INTO bronze.source (kind, tag, url, title, publisher, published_on, blob_path, policy_verdict, rights_note)
SELECT 'archive', 'LRY-1980', 'https://archive.org/details/lloyds-register-of-yachts-1980', 'Lloyd''s Register of Yachts 1980',
       'Lloyd''s Register', '1980-01-01', 'bronze_local/lry/LRY-1980_djvu.txt', 'GREEN_LICENSED', 'facts only (CC BY-NC-SA scan)'
WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'LRY-1980' AND url = 'https://archive.org/details/lloyds-register-of-yachts-1980');

-- 2. the designer as a party (naval architect)
INSERT INTO core.entity (entity_type, label)
SELECT 'party', 'Bill Tripp Jr.'
WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Bill Tripp Jr.' AND merged_into IS NULL);

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT p.entity_id, a.attr, to_jsonb(a.val), s.source_id, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'LRY 1980 lists designer William H. Tripp, Jr.', now(), a.note
  FROM core.entity p
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'LRY-1980' ORDER BY source_id LIMIT 1) s
  CROSS JOIN (VALUES ('party_name', 'Bill Tripp Jr.', 'full name William H. Tripp Jr.'),
                     ('party_role', 'naval_architect', NULL)) AS a(attr, val, note)
 WHERE p.entity_type = 'party' AND p.label = 'Bill Tripp Jr.' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- 3. "designed" links to the Bermuda 40 and its marks (curator-verified)
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, status)
SELECT p.entity_id, d.entity_id, 'designed', s.source_id, 'curator:bj', 'curator', 'accepted'
  FROM core.entity p
  JOIN core.entity d ON d.entity_type = 'design' AND d.merged_into IS NULL
                    AND d.label IN ('Hinckley Bermuda 40', 'Hinckley Bermuda 40 MKII', 'Hinckley Bermuda 40 MKIII')
  CROSS JOIN (SELECT source_id FROM bronze.source WHERE tag = 'LRY-1980' ORDER BY source_id LIMIT 1) s
 WHERE p.entity_type = 'party' AND p.label = 'Bill Tripp Jr.' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id
                     AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 4. the full name as written in Lloyd's, for future matching (the bare "Bill Tripp" stays ambiguous)
INSERT INTO ref.name_alias (kind, alias, canonical, status, confirmed_by, confirmed_on, note)
SELECT 'designer', 'William H. Tripp, Jr.', '{"Bill Tripp Jr."}', 'confirmed', 'BJ', current_date, 'BJ Nov 27: "it is bill tripp junior"'
WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias WHERE kind = 'designer' AND alias = 'William H. Tripp, Jr.');
