-- The Nala Project: migration 40 — "radar reflector" is not a radar (BJ Nov 27, 2026: "do migration 40").
-- A reflector is a passive metal target; only a radar set counts as the "Radar" feature.
UPDATE ref.equipment_feature SET pattern = '\mradar\M(?!\s+reflector)' WHERE feature = 'radar';

-- re-check every radar fact already found: keep it only if its page words still match without the reflector
SELECT core.decide_claim(c.claim_id, 'rejected', 'curator:bj', 'radar reflector is not a radar (migration 40)')
  FROM core.claim c
 WHERE c.attribute = 'feature' AND c.value->>'feature' = 'radar' AND c.recorded_to IS NULL AND c.status <> 'rejected'
   AND NOT (c.value->>'mention' ~* '\mradar\M(?!\s+reflector)');
