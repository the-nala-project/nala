-- BJ Dec 11 2026: "T37 S&S, T40 S&S, two different models of the Tartan builder". Tartan 40 had no designer.
-- Done on staging Dec 11; rerunnable. Live needs it in the next release along with the Tartan catalog groups
-- (37 ft split at 2000 -> Tartan 37; 40 ft split at 1984 and 2000 -> Tartan 40 for 1984-99; older/newer halves unnamed).
\set ON_ERROR_STOP on
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Dec 11 2026: Tartan 37 and Tartan 40 are both S&S, two different Tartan models'
  FROM core.entity p, core.entity d
 WHERE p.entity_type = 'party' AND p.label = 'Sparkman & Stephens' AND p.merged_into IS NULL
   AND d.entity_type = 'design' AND d.label = 'Tartan 40' AND d.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id
                     AND r.rel_type = 'designed' AND r.recorded_to IS NULL);
