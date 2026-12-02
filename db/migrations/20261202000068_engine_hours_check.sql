-- The Nala Project: migration 68 — engine hours honesty check (BJ Dec 2 2026: old mechanical diesels ran ~10,000 hours
-- before an overhaul, today's common-rail electronic engines don't; "a common trick is the engine hour gauge at some point
-- became 'disabled' and brokers will say engine hours on tachometer", like spinning a car's odometer back).
-- The engine reader (collector engines) now proposes 'engine_hours_note' facts on the hull from listing wording:
--   no_meter        "No hour meter", "Engine hours not recorded"
--   meter_mismatch  "Hour meter was not replaced when the engine was"
--   per_tach        "hours per tach"
--   meter_replaced  "Replace engine tachometer (2018)", "new hour meter": hours shown count from then
--   since_rebuild   "1,850 hours since rebuild": the engine's total is not given
-- and gold.hull_hours_flags adds 'hours_down': a later hours reading lower than an earlier one on the same engine.

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('engine_hours_note', '{hull}', 'json', NULL, true,
   '{"kind": "no_meter|meter_mismatch|per_tach|meter_replaced|since_rebuild", "year", "hours", "mention"}: what a listing says about the hour meter (migration 68)')
ON CONFLICT (attribute) DO NOTHING;

CREATE FUNCTION gold.hull_hours_flags(p_hull uuid)
RETURNS TABLE (kind text, year int, hours int, mention text, status text, url text, seen_on date)
LANGUAGE sql STABLE AS $$
  SELECT c.value->>'kind', (c.value->>'year')::int, (c.value->>'hours')::int, c.value->>'mention', c.status, s.url, lower(c.valid_period)
    FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
   WHERE c.entity_id = p_hull AND c.attribute = 'engine_hours_note' AND c.recorded_to IS NULL AND c.status <> 'rejected'
  UNION ALL
  -- hours that went down: a reading lower than an earlier one on the same (current) engine
  SELECT 'hours_down', NULL, r2.h,
         format('%s hours on %s, then %s hours on %s', r1.h, to_char(r1.d, 'Mon YYYY'), r2.h, to_char(r2.d, 'Mon YYYY')),
         r2.status, s.url, r2.d
    FROM core.relationship e
    JOIN LATERAL (SELECT (c.value #>> '{}')::int AS h, lower(c.valid_period) AS d FROM core.claim c
                   WHERE c.entity_id = e.from_entity AND c.attribute = 'engine_hours' AND c.recorded_to IS NULL AND c.status <> 'rejected') r1 ON true
    JOIN LATERAL (SELECT (c.value #>> '{}')::int AS h, lower(c.valid_period) AS d, c.status, c.source_id FROM core.claim c
                   WHERE c.entity_id = e.from_entity AND c.attribute = 'engine_hours' AND c.recorded_to IS NULL AND c.status <> 'rejected') r2
         ON r2.d > r1.d AND r2.h < r1.h
    LEFT JOIN bronze.source s ON s.source_id = r2.source_id
   WHERE e.to_entity = p_hull AND e.rel_type = 'engine_of' AND e.recorded_to IS NULL AND e.status <> 'rejected'
     AND (e.valid_period IS NULL OR upper_inf(e.valid_period))
$$;
