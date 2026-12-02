-- The Nala Project: migration 62 — the race matcher's first rule (her class name without its builder word) needs a word left,
-- not just a length: "Valiant 40" minus "Valiant" is "40", which matched every 40-footer ("Lyman-Morse 40"). Proposals are then
-- rebuilt; accepted and rejected decisions are kept.
CREATE OR REPLACE FUNCTION gold.propose_race_matches() RETURNS int LANGUAGE sql AS $$
  WITH names AS (
    SELECT c.entity_id AS hull_id, upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g')) AS nm
      FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
     WHERE c.attribute = 'name' AND c.status <> 'rejected' AND c.value_text <> ''
  ), cls AS (
    SELECT r.from_entity AS hull_id, d.label AS design FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity
     WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  ), m AS (
    SELECT DISTINCT n.hull_id, rr.result_id
      FROM bronze.race_result rr JOIN names n ON n.nm = upper(regexp_replace(rr.yacht, '[^A-Za-z0-9]', '', 'g'))
      JOIN cls ON cls.hull_id = n.hull_id
     WHERE rr.design IS NOT NULL AND (
           (regexp_replace(cls.design, '^\S+\s+', '') ~ '[A-Za-z]{2}'
            AND upper(regexp_replace(rr.design, '[^A-Za-z0-9]', '', 'g')) LIKE '%' || upper(regexp_replace(regexp_replace(cls.design, '^\S+\s+', ''), '[^A-Za-z0-9]', '', 'g')) || '%')
        OR upper(regexp_replace(cls.design, '[^A-Za-z0-9]', '', 'g')) LIKE '%' || upper(regexp_replace(rr.design, '[^A-Za-z0-9]', '', 'g')) || '%'
        -- builder + length as entered ("Hinckley B-40", "Hinckley 40" for the Hinckley Bermuda 40)
        OR (upper(rr.design) LIKE upper(split_part(cls.design, ' ', 1)) || '%'
            AND substring(rr.design FROM '([0-9]{2})') = substring(cls.design FROM '([0-9]{2})')))
  ), ins AS (
    INSERT INTO gold.hull_race (hull_id, result_id, method) SELECT hull_id, result_id, 'name + design' FROM m ON CONFLICT DO NOTHING RETURNING 1
  ) SELECT count(*)::int FROM ins;
$$;

DELETE FROM gold.hull_race WHERE status = 'proposed';
SELECT gold.propose_race_matches();
