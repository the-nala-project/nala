-- The Nala Project: migration 31 — undo an accidental "Select all → Power" (Nov 26 21:00 UTC: all 141 catalog groups;
-- BJ: "my mistake"), keep the 35 ft rule as it was (BJ: "the Baba 35 is a sailboat"; Ta Shings under 35 ft stay out),
-- mark boats of excluded models "not admitted", and keep a history of catalog decisions from now on.

-- 1. history: every catalog decision is logged (so a mistake can be undone exactly next time)
CREATE FUNCTION ref.log_design_cluster() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status OR NEW.model_name IS DISTINCT FROM OLD.model_name OR NEW.design_id IS DISTINCT FROM OLD.design_id THEN
    INSERT INTO core.change_log (event_type, actor, payload)
    VALUES ('catalog_decided', coalesce(NEW.decided_by, current_user),
            jsonb_build_object('cluster_id', NEW.cluster_id, 'builder', NEW.builder, 'length_ft', NEW.length_ft, 'year_min', NEW.year_min,
                               'from', OLD.status, 'to', NEW.status, 'model_from', OLD.model_name, 'model_to', NEW.model_name));
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER design_cluster_log AFTER UPDATE ON ref.design_cluster FOR EACH ROW EXECUTE FUNCTION ref.log_design_cluster();

-- 2. restore: every group switched at 21:00 goes back to Sail, except the groups marked Power on purpose earlier
UPDATE ref.design_cluster dc
   SET status = CASE WHEN (dc.builder, dc.length_ft, dc.year_min) IN (
                            ('Hinckley', 36, 1990),        -- Picnic Boats
                            ('Sabre Yachts', 38, 2000),    -- Sabre 38 Express
                            ('Sabre Yachts', 45, 0), ('Sabre Yachts', 47, 0), ('Sabre Yachts', 48, 0), ('Sabre Yachts', 53, 0), -- Salon Express line
                            ('Little Harbor', 34, 0),      -- WhisperJet
                            ('Ta Shing', 35, 1995), ('Ta Shing', 45, 1990), ('Ta Shing', 57, 0))  -- Nordhavn sizes
                     THEN 'power' ELSE 'sail' END,
       decided_by = 'restore:accidental-select-all', decided_at = now()
 WHERE dc.status = 'power' AND dc.decided_at >= '2026-11-26 21:00:00+00' AND dc.decided_at < '2026-11-26 21:01:00+00';

-- 3. the 35 ft rule (unchanged: 0.5 ft registry tolerance, Morris rule, exception list) applied to every group that isn't Power
UPDATE ref.design_cluster SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

-- 4. boats whose model has catalog groups but none Sail (excluded by BJ or the size rule): "not admitted".
--    Facts stay; the boats leave the lists, the fleet and the reports. (Applies again whenever a model is excluded.)
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT DISTINCT h.entity_id, 'admission_status', to_jsonb('rejected'::text), 'curator_observed', 'rule:catalog-excluded', 'system',
       'curator_observed', 'accepted', 'rule:catalog-excluded', now(), 'its model is excluded in the catalog (power / under 35 ft)', now(),
       'model: ' || d.label
  FROM core.entity h
  JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND h.created_by IN ('extractor:uscg-fleet-v1', 'extractor:canada-v1')
   AND EXISTS (SELECT 1 FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id)
   AND NOT EXISTS (SELECT 1 FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status = 'sail')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'admission_status' AND x.recorded_to IS NULL);
