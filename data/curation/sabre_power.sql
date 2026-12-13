-- Sabre motor yachts listed as sailboats (BJ Dec 13 2026: the 53-footer is a powerboat; "Sabre never went bigger than 46 feet in sail").
-- Coast Guard hull numbers name the model: HWSX50.. = 52 Salon Express, HWSL7... = Sabreline 47, HWS48.../HWS46... at 47.3-47.6 ft = 48 Salon Express,
-- HWSX40.. at 34.5 ft = 34 Hardtop Express. Safe to run twice. Nothing is deleted: old links are retired, new ones added.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE mv(o text, was text, new text) ON COMMIT DROP;
INSERT INTO mv VALUES
 ('1251021','Sabre 53','Sabre 52 Salon Express'), ('1204521','Sabre 53 (2000 on)','Sabre 52 Salon Express'),
 ('1208619','Sabre 53 (2000 on)','Sabre 52 Salon Express'), ('1250593','Sabre 53 (2000 on)','Sabre 52 Salon Express'),
 ('1047118','Sabre 47','Sabreline 47'), ('1058947','Sabre 47','Sabreline 47'), ('1068019','Sabre 47','Sabreline 47'),
 ('1097247','Sabre 47 (2000 on)','Sabreline 47 (2000 on)'), ('1111341','Sabre 47 (2000 on)','Sabreline 47 (2000 on)'),
 ('1120338','Sabre 47 (2000 on)','Sabreline 47 (2000 on)'),
 ('1233463','Sabre 47 (2000 on)','Sabre 48 Salon Express (2000 on)'), ('1233785','Sabre 47 (2000 on)','Sabre 48 Salon Express (2000 on)'),
 ('1234999','Sabre 47 (2000 on)','Sabre 48 Salon Express (2000 on)'), ('1245819','Sabre 47 (2000 on)','Sabre 48 Salon Express (2000 on)'),
 ('1245749','Sabre 47 (2000 on)','Sabre 48 Salon Express (2000 on)'),
 ('1195724','Sabre 35 (2000 on)','Sabre 34 Hardtop Express'), ('1202672','Sabre 35 (2000 on)','Sabre 34 Hardtop Express'),
 ('1210735','Sabre 35 (2000 on)','Sabre 34 Hardtop Express'), ('1223737','Sabre 35 (2000 on)','Sabre 34 Hardtop Express');
CREATE TEMP TABLE todo ON COMMIT DROP AS
SELECT r.rel_id, r.from_entity AS hull, n.entity_id AS new_design, mv.*
  FROM mv JOIN core.entity h ON h.entity_type='hull' AND h.merged_into IS NULL AND h.label LIKE '%[USCG '||mv.o||']'
  JOIN core.relationship r ON r.from_entity=h.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted'
  JOIN core.entity d ON d.entity_id=r.to_entity AND d.label=mv.was AND d.entity_type='design'
  JOIN core.entity n ON n.entity_type='design' AND n.merged_into IS NULL AND n.label=mv.new;
SELECT was, new, count(*) AS moving FROM todo GROUP BY 1,2 ORDER BY 1,2;
UPDATE core.relationship r SET status='superseded', recorded_to=now() FROM todo t WHERE r.rel_id=t.rel_id;
INSERT INTO core.relationship (from_entity,to_entity,rel_type,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,note)
SELECT hull,new_design,'instance_of_design','curator:bj','curator','single_source','accepted','curator:bj',now(),
       'Motor yacht, not sail: Coast Guard hull number and size give the model (BJ Dec 13 2026)' FROM todo;
-- every Sabre motor class that had no "power" mark, the emptied ones too
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT e.entity_id,'vessel_type','"power"'::jsonb,'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),
       'Sabre motor yacht; Sabre sailboats stop at 46 ft (BJ Dec 13 2026)',now()
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label IN
   ('Sabre 53','Sabre 53 (2000 on)','Sabre 47','Sabre 47 (2000 on)','Sabre 35 (2000 on)','Sabre 42 Hard Top Express','Sabre 42 Fly Bridge Sedan',
    'Sabre 45 Salon Express','Sabre 48 Flybridge Sedan','Sabre 38 Salon Express','Sabre 40 Sedan')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=e.entity_id AND x.attribute='vessel_type' AND x.recorded_to IS NULL AND x.status='accepted');
SELECT e.label, gold.design_kind(e.entity_id) AS kind, (SELECT count(*) FROM core.relationship r WHERE r.to_entity=e.entity_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted') AS boats
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label ~ '^Sabre(line)? (34 Hard|35|47|48|52|53|42 [FH]|45 S|38 S|40 S)' ORDER BY 1;
COMMIT;
