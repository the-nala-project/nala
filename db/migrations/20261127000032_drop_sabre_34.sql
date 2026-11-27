-- The Nala Project: migration 32 — BJ Nov 27, 2026: "Sabre 34 is a one-off exception ... skip it for now, disregard all Sabre 34s".
-- Off the exception list; its catalog group skipped by the 35 ft rule; every Sabre 34 boat marked "not admitted"
-- (facts kept, so they can come back later in one step).
DELETE FROM ref.admission_exception WHERE model = 'Sabre 34';

UPDATE ref.design_cluster SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT DISTINCT h.entity_id, 'admission_status', to_jsonb('rejected'::text), 'curator_observed', 'curator:bj', 'curator',
       'curator_observed', 'accepted', 'curator:bj', now(), 'BJ: disregard all Sabre 34s for now', now(), 'model: Sabre 34'
  FROM core.entity h
  JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Sabre 34'
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'admission_status' AND x.recorded_to IS NULL);
