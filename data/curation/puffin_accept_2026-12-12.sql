-- PUFFIN, USCG 645773, 1982 Tartan 37 (BJ Dec 12 2026: "push puffin, resort to USCG info for conflict").
-- All facts are USCG except the MMSI (FCC licence WDQ9246, which names vessel Puffin, USCG 645773): no conflict. Rerunnable.
BEGIN;
UPDATE core.claim SET status = 'accepted', decided_by = 'curator:bj', decided_at = now(), accepted_at = now(),
       decision_reason = 'BJ Dec 12 2026: PUFFIN accepted; USCG wins on conflict (none found)'
 WHERE entity_id = '98a7225e-fd83-453e-a755-74eb66d87602' AND recorded_to IS NULL AND status = 'proposed';
UPDATE core.relationship SET status = 'accepted', decided_by = 'curator:bj', decided_at = now(),
       decision_reason = 'BJ Dec 12 2026: PUFFIN accepted'
 WHERE from_entity = '98a7225e-fd83-453e-a755-74eb66d87602' AND recorded_to IS NULL AND status = 'proposed'
   AND rel_type IN ('instance_of_design', 'hull_built_by');
SELECT attribute || ' = ' || value_text || ' (' || status || ')' FROM core.claim
 WHERE entity_id = '98a7225e-fd83-453e-a755-74eb66d87602' AND recorded_to IS NULL ORDER BY 1;
COMMIT;
