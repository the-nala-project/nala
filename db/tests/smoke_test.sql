-- Smoke test for migrations 1-4. Run via db/tests/run_smoke.sh, which wraps everything in BEGIN ... ROLLBACK.
\set ON_ERROR_STOP on
\pset footer off
\echo '== 1. Sources (bronze metadata)'
INSERT INTO bronze.source (tag, kind, url, title, publisher, rights_note) VALUES
 ('SW','designer','https://stephenswaring.com/yachts/anna/','Anna','Stephens Waring','facts only'),
 ('MBZ','press','https://mainebiz.biz/article/lyman-morse-launches-new-breed-of-boat/','Lyman-Morse launches new breed of boat','Mainebiz','facts only'),
 ('LM-VID1','video','https://www.lymanmorse.com/project/anna/','Part 1: Planking ANNA','Lyman-Morse','link/embed only'),
 ('YW','press','https://www.yachtingworld.com/extraordinary-boats/anna-modern-classic-yacht-technology-124753','Anna (Yachting World)','Yachting World','facts only'),
 ('LRY-1980','registry','https://archive.org/details/lloyds-register-of-yachts-1980','Lloyd''s Register of Yachts 1980','Lloyd''s Register','public archive'),
 ('BBY-BRK','broker','https://brokerage.brooklinboatyard.com/','Brooklin Boat Yard brokerage','Brooklin Boat Yard','facts only');

\echo '== 2. Entities'
CREATE TEMP TABLE ids (k text PRIMARY KEY, id uuid);
WITH ins AS (
  INSERT INTO core.entity (entity_type, label) VALUES
   ('party','Stephens Waring Yacht Design'),('party','Lyman-Morse Boatbuilding'),('design','ANNA (one-off 65)'),
   ('hull','ANNA (Lyman-Morse 2018)'),('hull','ANNA (Brooklin S&S 56, 2007)'),('hull','OLINA II (B-40, 1969)'),
   ('party','Henry R. Hinckley & Co.'),('design','Bermuda 40'),('party','William H. Tripp Jr.')
  RETURNING entity_id, label)
INSERT INTO ids SELECT label, entity_id FROM ins;

-- helper: claim insert by labels
CREATE TEMP TABLE src AS SELECT DISTINCT ON (tag) tag, source_id FROM bronze.source ORDER BY tag, source_id;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence)
SELECT i.id, v.attr, v.val::jsonb, v.vp::daterange, s.source_id, v.loc, v.ev, v.basis, v.by, v.kind, v.conf
FROM (VALUES
 ('Stephens Waring Yacht Design','party_name','"Stephens Waring Yacht Design"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('Stephens Waring Yacht Design','party_kind','"firm"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('Lyman-Morse Boatbuilding','party_name','"Lyman-Morse Boatbuilding"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('ANNA (one-off 65)','design_name','"ANNA"','(,)','SW',NULL,'text',NULL,'extractor:v0','agent','single_source'),
 ('ANNA (Lyman-Morse 2018)','name','"ANNA"','[2018-04-02,)','MBZ',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','launched_on','"2017-01-01"','(,)','SW','spec table "launch 2017"','text','designed','extractor:v0','agent','single_source'),
 ('ANNA (Lyman-Morse 2018)','launched_on','"2018-04-02"','(,)','MBZ','para 1','text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','year_built','2018','(,)','YW','Specification','text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','build_country','"US"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','build_area','"ME"','(,)','YW',NULL,'text',NULL,'extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','loa_ft','65.5','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','lwl_ft','47.83','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','beam_ft','16.83','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','displacement_lb','57000','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','sail_area_sqft','2040','(,)','SW',NULL,'text','designed','extractor:v0','agent','multi_source'),
 ('ANNA (Lyman-Morse 2018)','construction_detail','"wood cold-molded, aramid-fiber infused"','(,)','LM-VID1','t=00:01:17','video','curator_observed','curator:bernard','curator','curator_observed'),
 ('ANNA (Brooklin S&S 56, 2007)','name','"ANNA"','(,)','BBY-BRK',NULL,'text',NULL,'extractor:v0','agent','broker_claimed'),
 ('ANNA (Brooklin S&S 56, 2007)','year_built','2007','(,)','BBY-BRK',NULL,'text',NULL,'extractor:v0','agent','broker_claimed'),
 ('OLINA II (B-40, 1969)','name','"OLINA II"','(,)','LRY-1980','line 37164','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','former_name','"ARCTURUS"','(,)','LRY-1980','line 37165','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','official_number','"520884"','(,)','LRY-1980','line 37166','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('OLINA II (B-40, 1969)','year_built','1969','(,)','LRY-1980','line 37166','registry','registry','extractor:lloyds-v0','agent','single_source'),
 ('Henry R. Hinckley & Co.','party_name','"Henry R. Hinckley & Co."','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('Bermuda 40','design_name','"Bermuda 40"','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('Bermuda 40','brand','"Hinckley"','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source'),
 ('William H. Tripp Jr.','party_name','"William H. Tripp Jr."','(,)','LRY-1980',NULL,'registry',NULL,'extractor:lloyds-v0','agent','single_source')
) AS v(lbl, attr, val, vp, tag, loc, ev, basis, by, kind, conf)
JOIN ids i ON i.k = v.lbl JOIN src s ON s.tag = v.tag;

\echo '== 3. Curator accepts claims (launch 2018 wins; 2017 rejected)'
SELECT core.decide_claim(claim_id, 'accepted', 'curator:bernard', 'smoke test')
  FROM core.claim WHERE NOT (attribute = 'launched_on' AND value_text = '2017-01-01')
                    AND entity_id <> (SELECT id FROM ids WHERE k = 'OLINA II (B-40, 1969)');
SELECT core.decide_claim(claim_id, 'rejected', 'curator:bernard', 'launch-day press, builder and YW all say 2018')
  FROM core.claim WHERE attribute = 'launched_on' AND value_text = '2017-01-01';

\echo '== 4. Guards (each must be refused)'
DO $$ BEGIN
  UPDATE core.claim SET status = 'accepted' WHERE attribute = 'launched_on' AND value_text = '2017-01-01';
  RAISE EXCEPTION 'FAIL: overlapping accepted claim allowed';
EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: second accepted launch date refused (exclusion constraint)'; END $$;
DO $$ BEGIN
  UPDATE core.claim SET value = '66'::jsonb WHERE attribute = 'loa_ft';
  RAISE EXCEPTION 'FAIL: claim value changed';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: claim value is immutable'; END $$;
DO $$ BEGIN
  DELETE FROM core.change_log WHERE log_id = (SELECT min(log_id) FROM core.change_log);
  RAISE EXCEPTION 'FAIL: change log row deleted';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: change log is append-only'; END $$;
DO $$ BEGIN
  INSERT INTO core.claim (entity_id, attribute, value) SELECT id, 'loa_ft', '"sixty-five"' FROM ids WHERE k LIKE 'ANNA (Lyman%';
  RAISE EXCEPTION 'FAIL: text accepted for a number';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: datatype checked against the attribute catalog'; END $$;

\echo '== 5. Bitemporal: a correction supersedes, history is kept'
SELECT clock_timestamp() AS t1 \gset
SELECT pg_sleep(0.2);
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, basis)
SELECT id, 'loa_ft', '65.6', (SELECT source_id FROM src WHERE tag='YW'), 'curator:bernard', 'curator', 'curator_observed', 'measured'
  FROM ids WHERE k = 'ANNA (Lyman-Morse 2018)';
SELECT core.decide_claim(max(claim_id), 'accepted', 'curator:bernard', 'hypothetical re-measure (test)') FROM core.claim WHERE attribute='loa_ft';
SELECT 'as of t1 (before correction)' AS view, value_text AS loa_ft FROM core.claims_as_of(:'t1'::timestamptz) c
  JOIN ids i ON i.id = c.entity_id WHERE i.k = 'ANNA (Lyman-Morse 2018)' AND c.attribute = 'loa_ft'
UNION ALL
SELECT 'now', value_text FROM gold.claim_current c JOIN ids i ON i.id = c.entity_id
 WHERE i.k = 'ANNA (Lyman-Morse 2018)' AND c.attribute = 'loa_ft';

\echo '== 6. Relationships (lineage) and gold.hull'
INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, source_id, asserted_by, confidence)
SELECT (SELECT id FROM ids WHERE k=f), (SELECT id FROM ids WHERE k=t), rt, rl, (SELECT source_id FROM src WHERE tag=tg), 'extractor:v0', 'multi_source'
FROM (VALUES ('Stephens Waring Yacht Design','ANNA (one-off 65)','designed','lead','SW'),
             ('ANNA (Lyman-Morse 2018)','ANNA (one-off 65)','instance_of_design',NULL,'SW'),
             ('ANNA (Lyman-Morse 2018)','Lyman-Morse Boatbuilding','hull_built_by',NULL,'YW'),
             ('William H. Tripp Jr.','Bermuda 40','designed','lead','LRY-1980'),
             ('OLINA II (B-40, 1969)','Bermuda 40','instance_of_design',NULL,'LRY-1980'),
             ('OLINA II (B-40, 1969)','Henry R. Hinckley & Co.','hull_built_by',NULL,'LRY-1980')) v(f,t,rt,rl,tg);
UPDATE core.relationship SET status='accepted', decided_by='curator:bernard', decided_at=now();
\x on
SELECT name, launched_on, year_built, loa_ft, lwl_ft, beam_ft, displacement_lb, sail_area_sqft, construction_detail,
       design_name, designers, builders, hull_speed_kn, d_l, sa_d, csf, comfort_ratio, origin_rank, origin_in_scope, banned_brand
  FROM gold.hull WHERE label = 'ANNA (Lyman-Morse 2018)';
\x off
\echo '-- name collision: two ANNAs stay separate entities'
SELECT label, name, year_built FROM gold.hull WHERE name = 'ANNA' ORDER BY year_built;

\echo '== 7. Curator queue (OLINA II Lloyd''s claims still waiting for Bernard)'
SELECT item, label, what, value, confidence, locator, source, conflicts FROM gold.curator_queue ORDER BY label, what;

\echo '== 8. Graph (Apache AGE)'
SELECT core.rebuild_graph();
SET search_path = ag_catalog, "$user", public;
SELECT * FROM cypher('nala', $$ MATCH (p:Party)-[:DESIGNED]->(d:Design)<-[:INSTANCE_OF_DESIGN]-(h:Hull)
                               RETURN p.label, d.label, h.label $$) AS (designer agtype, design agtype, hull agtype);
RESET search_path;

\echo '== 9. Change log (the redo log) — event counts'
SELECT event_type, count(*) FROM core.change_log GROUP BY 1 ORDER BY 2 DESC;
