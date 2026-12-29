-- BJ Dec 29 2026: JESS CONN, the first Nordhavn 80 (now KESTREL), his exception to the size he documents ("the story is too compelling").
-- The Nordhavn 80 class (Jeff Leishman, Nordhavn; a trawler, modern) and her record with her former name. No owner named. Adds only; rerunnable.
\set ON_ERROR_STOP on
BEGIN;
DO $$ DECLARE bad text; BEGIN
  SELECT string_agg(l, '; ') INTO bad FROM (VALUES ('Nordhavn'), ('Jeff Leishman')) x(l)
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = 'party' AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;

CREATE TEMP TABLE s (tag text, kind text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('NH-N80', 'builder', 'https://nordhavn.com/nordhavn-yacht-models/n80/', 'Nordhavn 80', 'Nordhavn'),
  ('BI-KESTREL', 'press', 'https://www.boatinternational.com/yachts/the-superyacht-directory/nordhavn-80-13925', 'Kestrel (ex Jess Conn), Nordhavn 80', 'Boat International'),
  ('PYB-N80-AGROUND', 'press', 'https://www.poweryachtblog.com/2023/05/nordhavn-aground-in-ocean-reef-florida.html', 'Nordhavn aground in Ocean Reef, Florida', 'PowerYacht Blog'),
  ('NC-JESSCONN-SOLD', 'press', 'https://nantucketcurrent.com/news/party-yacht-jess-conn-leaves-nantucket-harbor-to-be-sold', 'Party Yacht Jess Conn Leaves Nantucket Harbor To Be Sold', 'Nantucket Current');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Nordhavn 80'), ('hull', 'KESTREL (Nordhavn 80 2021) [hull 80-01]')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Nordhavn' AND merged_into IS NULL) AS nh,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Jeff Leishman' AND merged_into IS NULL) AS jl,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nordhavn 80' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull'   AND label = 'KESTREL (Nordhavn 80 2021) [hull 80-01]' AND merged_into IS NULL) AS h,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://nordhavn.com/nordhavn-yacht-models/n80/') AS s_n,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.boatinternational.com/yachts/the-superyacht-directory/nordhavn-80-13925') AS s_b,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.poweryachtblog.com/2023/05/nordhavn-aground-in-ocean-reef-florida.html') AS s_p;

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'JESS CONN, BJ Dec 29 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
    (c, 'design_name', '"Nordhavn 80"'::jsonb, s_n, 'designed'), (c, 'brand', '"Nordhavn"', s_n, 'designed'), (c, 'vessel_type', '"power"', s_n, 'designed'),
    (c, 'power_style', '"trawler"', s_n, 'designed'), (c, 'hull_material', '"Fiberglass"', s_n, 'designed'),
    (h, 'name', '"KESTREL"', s_b, 'as_built'), (h, 'former_name', '"JESS CONN"', s_b, 'as_built'), (h, 'year_built', '2021', s_b, 'as_built'),
    (h, 'hull_no', '"80-01"', s_p, 'as_built'), (h, 'loa_ft', '80.67', s_n, 'as_built'), (h, 'beam_ft', '23.33', s_b, 'as_built'),
    (h, 'draft_max_ft', '6.79', s_n, 'as_built'), (h, 'vessel_type', '"power"', s_b, 'as_built')) x(e, a, v, src, b)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = x.e AND y.attribute = x.a AND y.value = x.v AND y.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type, decision_reason)
SELECT c, 'design_era', '"modern"'::jsonb, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text', 'first hull 2021, BJ Dec 29 2026'
  FROM k WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = k.c AND x.attribute = 'design_era' AND x.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), note
  FROM k CROSS JOIN LATERAL (VALUES (jl, c, 'designed', s_b, 'Nordhavn 80, Jeff Leishman'), (c, nh, 'built_by', s_n, 'Nordhavn 80, Nordhavn'),
       (h, c, 'instance_of_design', s_p, 'hull 80-01, the first Nordhavn 80'), (h, nh, 'hull_built_by', s_b, 'Nordhavn, 2021')) x(f, t, rel, src, note)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);

SELECT e.label || ': ' || (SELECT count(*) FROM core.claim c WHERE c.entity_id = e.entity_id AND c.recorded_to IS NULL) || ' facts'
  FROM core.entity e WHERE e.merged_into IS NULL AND e.label IN ('Nordhavn 80', 'KESTREL (Nordhavn 80 2021) [hull 80-01]') ORDER BY 1;
COMMIT;
