-- Power and sail mixed up by builder and length, second part (BJ Dec 13 2026: "Yes, all of it"). Run after sabre_power.sql and power_not_sail.sql.
-- Boats are placed by the hull number in the Coast Guard file. Safe to run twice; nothing is deleted, old links and marks are retired.
--   PAI57/62/64/68 = Nordhavn (Pacific Asian Enterprises), filed as "Ta Shing"; PAI56 = the Nordhavn 56 motorsailer. TSQ = Ta Shing's own, stays.
--   Hinckley 36: 33 boats 1954-74, 9.3-9.5 ft beam, all sail. Not renamed (Pilot or not is BJ's call).
\set ON_ERROR_STOP on
BEGIN;
-- 1. the classes that only change name
CREATE TEMP TABLE rn(was text, new text) ON COMMIT DROP;
INSERT INTO rn VALUES ('Ta Shing 63','Nordhavn 62'), ('Ta Shing 63 (2000 on)','Nordhavn 62 (2000 on)'), ('Ta Shing 64','Nordhavn 64'), ('Ta Shing 68','Nordhavn 68');
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM rn WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label IN (rn.was, rn.new)) <> 1)
  THEN RAISE EXCEPTION 'a Ta Shing / Nordhavn class is missing or doubled'; END IF;
END $$;
UPDATE core.entity e SET label = rn.new FROM rn WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label = rn.was;

-- 2. new classes
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', l, 'curator:bj' FROM (VALUES ('Nordhavn 57'), ('Nordhavn 57 (2000 on)'), ('Cape Dory 28 (power)')) v(l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type='design' AND e.label=l AND e.merged_into IS NULL);
INSERT INTO core.relationship (from_entity,to_entity,rel_type,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,note)
SELECT n.entity_id, b.to_entity, 'built_by','curator:bj','curator','single_source','accepted','curator:bj',now(),'builder as in the Coast Guard file'
  FROM (VALUES ('Nordhavn 57','Ta Shing 58'), ('Nordhavn 57 (2000 on)','Ta Shing 58 (2000 on)'), ('Cape Dory 28 (power)','Cape Dory 28')) v(new, old)
  JOIN core.entity n ON n.entity_type='design' AND n.label=v.new AND n.merged_into IS NULL
  JOIN core.entity o ON o.entity_type='design' AND o.label=v.old AND o.merged_into IS NULL
  JOIN core.relationship b ON b.from_entity=o.entity_id AND b.rel_type='built_by' AND b.recorded_to IS NULL AND b.status='accepted'
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity=n.entity_id AND x.rel_type='built_by' AND x.recorded_to IS NULL);

-- 3. boats that belong in another class, by hull number
CREATE TEMP TABLE todo ON COMMIT DROP AS
SELECT x.*, n.entity_id AS new_design FROM (
  SELECT r.rel_id, r.from_entity AS hull, d.label AS was, u.hn,
         CASE WHEN d.label LIKE 'Ta Shing 58%' AND u.hn LIKE 'PAI57%' THEN CASE WHEN u.build_year >= 2000 THEN 'Nordhavn 57 (2000 on)' ELSE 'Nordhavn 57' END
              WHEN d.label LIKE 'Ta Shing 58%' AND u.hn LIKE 'PAI56%' THEN 'Nordhavn 56 MS'
              WHEN d.label = 'Cape Dory 28' AND u.hn LIKE 'CPDDD%' AND u.breadth_ft >= 9.5 THEN 'Cape Dory 28 (power)'
              WHEN d.label LIKE 'Sabre 402%' AND u.hn LIKE 'HWSL4%' THEN 'Sabre 40 Express' END AS new
    FROM core.entity d JOIN core.relationship r ON r.to_entity=d.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted'
    JOIN core.entity h ON h.entity_id=r.from_entity
    JOIN LATERAL (SELECT coalesce(nullif(hin,''),hull_number) AS hn, breadth_ft, build_year::int AS build_year FROM bronze.uscg_vessel v
                   WHERE v.official_number=substring(h.label from '\[USCG ([0-9]+)\]') ORDER BY snapshot DESC LIMIT 1) u ON true
   WHERE d.entity_type='design' AND d.merged_into IS NULL AND d.label IN ('Ta Shing 58','Ta Shing 58 (2000 on)','Cape Dory 28','Sabre 402','Sabre 402 (2000 on)')) x
  JOIN core.entity n ON n.entity_type='design' AND n.merged_into IS NULL AND n.label=x.new;
SELECT was, new, count(*) AS moving FROM todo GROUP BY 1,2 ORDER BY 1,2;
UPDATE core.relationship r SET status='superseded', recorded_to=now(), decided_by='curator:bj', decided_at=now(), decision_reason='hull number is another model (BJ Dec 13 2026)' FROM todo t WHERE r.rel_id=t.rel_id;
INSERT INTO core.relationship (from_entity,to_entity,rel_type,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,note)
SELECT hull,new_design,'instance_of_design','curator:bj','curator','single_source','accepted','curator:bj',now(),'Hull number '||hn||' in the Coast Guard file (BJ Dec 13 2026)' FROM todo;
-- the class name written into each boat's own record follows her class
UPDATE core.entity h SET label = regexp_replace(h.label, '\((Ta Shing [0-9]+|Taswell 56|Sabre 402|Cape Dory 28|design to choose) ', '('||regexp_replace(t.new,' \((2000 on|power)\)$','')||' ')
  FROM todo t WHERE h.entity_id=t.hull;
UPDATE core.entity h SET label = regexp_replace(h.label, '\((Ta Shing 6[348]|design to choose) ', '('||regexp_replace(d.label,' \(2000 on\)$','')||' ')
  FROM core.relationship r JOIN core.entity d ON d.entity_id=r.to_entity AND d.entity_type='design' AND d.merged_into IS NULL AND d.label ~ '^Nordhavn 6[248]'
 WHERE r.from_entity=h.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted' AND h.label ~ '\((Ta Shing 6[348]|design to choose) ';

-- 4. the sail or power mark
CREATE TEMP TABLE mk ON COMMIT DROP AS
SELECT e.entity_id, e.label, CASE WHEN e.label='Hinckley 36' THEN '"sail"'::jsonb ELSE '"power"'::jsonb END AS v
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL
   AND e.label IN ('Hinckley 36','Nordhavn 57','Nordhavn 57 (2000 on)','Nordhavn 62','Nordhavn 62 (2000 on)','Nordhavn 64','Nordhavn 68',
                   'Cape Dory 35','Cape Dory 28 (power)','Robinhood 33','Robinhood 33 (2000 on)');
UPDATE core.claim c SET status='superseded', recorded_to=clock_timestamp(), decided_by='curator:bj', decided_at=clock_timestamp(),
       decision_reason='sail and power mixed up by builder and length (BJ Dec 13 2026)'
  FROM mk WHERE c.entity_id=mk.entity_id AND c.attribute='vessel_type' AND c.recorded_to IS NULL AND c.value<>mk.v;
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT entity_id,'vessel_type',v,'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),'Coast Guard hull type, beam and hull number (BJ Dec 13 2026)',now()
  FROM mk WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=mk.entity_id AND x.attribute='vessel_type' AND x.recorded_to IS NULL AND x.status='accepted');
-- the newer twin carries the same "modern" mark as the others
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT entity_id,'design_era','"modern"'::jsonb,'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),'built 2000 and later',now()
  FROM mk WHERE label='Nordhavn 57 (2000 on)' AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=mk.entity_id AND x.attribute='design_era' AND x.recorded_to IS NULL);

-- 5. length and beam that were the middle of the mixed group: worked out again from the boats now in each class
CREATE TEMP TABLE fig ON COMMIT DROP AS
SELECT d.entity_id, a.attribute, a.v FROM (
  SELECT d.entity_id, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY u.length_ft)::numeric,1) AS l, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY u.breadth_ft)::numeric,1) AS b
    FROM core.entity d JOIN core.relationship r ON r.to_entity=d.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted'
    JOIN core.entity h ON h.entity_id=r.from_entity
    JOIN LATERAL (SELECT length_ft, breadth_ft FROM bronze.uscg_vessel v WHERE v.official_number=substring(h.label from '\[USCG ([0-9]+)\]') ORDER BY snapshot DESC LIMIT 1) u ON true
   WHERE d.entity_type='design' AND d.merged_into IS NULL AND d.label IN ('Ta Shing 58','Ta Shing 58 (2000 on)','Nordhavn 57','Nordhavn 57 (2000 on)','Cape Dory 28 (power)') GROUP BY 1) d
  CROSS JOIN LATERAL (VALUES ('loa_ft', to_jsonb(l)), ('beam_ft', to_jsonb(b))) a(attribute, v);
UPDATE core.claim c SET status='superseded', recorded_to=clock_timestamp(), decided_by='curator:bj', decided_at=clock_timestamp(), decision_reason='median of two different boats together'
  FROM fig WHERE c.entity_id=fig.entity_id AND c.attribute=fig.attribute AND c.recorded_to IS NULL AND c.basis='class_proxy' AND c.value::text::numeric<>fig.v::text::numeric;
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT entity_id,attribute,v,'class_proxy','curator:bj','curator','curator_observed','accepted','curator:bj',now(),'middle figure of the boats on file',now()
  FROM fig WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=fig.entity_id AND x.attribute=fig.attribute AND x.recorded_to IS NULL AND x.status='accepted');

-- 6. the size rules, so the next load does not file them wrong again: one clear class keeps its rule with the right mark, a mixed size goes to curation
UPDATE ref.design_cluster c SET status='power', decided_by='curator:bj', decided_at=now() FROM core.entity e
 WHERE e.entity_id=c.design_id AND c.status<>'power' AND e.label IN ('Nordhavn 62','Nordhavn 62 (2000 on)','Nordhavn 64','Nordhavn 68','Nordhavn 35 Coastal Pilot (?)','Cape Dory 35','Robinhood 33','Robinhood 33 (2000 on)');
UPDATE ref.design_cluster c SET status='sail', decided_by='curator:bj', decided_at=now() FROM core.entity e
 WHERE e.entity_id=c.design_id AND c.status<>'sail' AND e.label='Hinckley 36';
UPDATE ref.design_cluster c SET design_id=NULL, status='new', decided_by=NULL, decided_at=NULL FROM core.entity e
 WHERE e.entity_id=c.design_id AND (e.label IN ('Ta Shing 58','Ta Shing 58 (2000 on)','Sabre 53','Sabre 53 (2000 on)','Sabre 47','Sabre 47 (2000 on)','Sabre 35','Sabre 35 (2000 on)')
        OR (e.label LIKE 'Sabre 402%' AND c.median_beam>=13.8));

SELECT e.label, gold.design_kind(e.entity_id) AS kind, gold.is_modern(e.entity_id) AS modern,
       (SELECT count(*) FROM core.relationship r WHERE r.to_entity=e.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted') AS boats,
       (SELECT string_agg(c.attribute||' '||c.value::text, ', ' ORDER BY c.attribute) FROM core.claim c WHERE c.entity_id=e.entity_id AND c.attribute IN ('loa_ft','beam_ft') AND c.recorded_to IS NULL AND c.status='accepted') AS figures
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label ~ '^(Ta Shing (5[78]|6)|Nordhavn|Hinckley 36|Cape Dory (28|35)|Robinhood 33|Sabre 40( Ex|2))' ORDER BY 1;
COMMIT;
