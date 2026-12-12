-- Gozzard Yachts and Pacific Seacraft are still in business (BJ Dec 12 2026). Adds facts only; changes and removes nothing.
-- Gozzard: https://gozzard.com (family owned, third generation, Current Production, Goderich ON).
-- Pacific Seacraft: USCG manufacturer file, MIC PCS, "In Business", Washington NC, modified 2026-02-17; Cruising World Oct 2024.
-- Run only as: infra/envs/live/mutate.sh bash data/curation/gozzard_active_live.sh
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at,
                        decision_reason, accepted_at, locator)
SELECT p.entity_id, f.attribute, to_jsonb(f.val), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 12 2026: still in business', now(), f.src
  FROM (VALUES ('Gozzard Yachts', 'party_status', 'active'::text, 'https://gozzard.com/'),
               ('Gozzard Yachts', 'website', 'https://gozzard.com/', 'https://gozzard.com/'),
               ('Pacific Seacraft', 'party_status', 'active', 'https://uscgboating.org/content/manufacturers-identification-detail.php?id=9519'),
               ('Pacific Seacraft', 'location', 'Washington, NC', 'https://uscgboating.org/content/manufacturers-identification-detail.php?id=9519')
       ) f(yard, attribute, val, src)
  JOIN core.entity p ON p.entity_type = 'party' AND p.label = f.yard AND p.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = f.attribute AND c.recorded_to IS NULL);
SELECT e.label, c.attribute, c.value_text, c.status FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id
 WHERE e.entity_type = 'party' AND e.merged_into IS NULL AND e.label IN ('Gozzard Yachts', 'Pacific Seacraft') AND c.recorded_to IS NULL ORDER BY 1, 2;
COMMIT;
