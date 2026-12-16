-- Shannon boats in their right classes (BJ "Yes, all of it", Dec 15 2026, after seeing the list). The loader had grouped them by registered length;
-- Shannon writes the model in the hull number (NHN43 = 43, NHN37 = 37, NHN32 of 1986-93 = Brendan 32, NHN36 = Voyager 36, NHN50 = 50/51, NHN47 = 47/52).
-- By size, year or serial only: FORTUNA, PURSUIT (Brendan 32), PUCK (38). Boats built 2000 on go to the "(2000 on)" twin, as everywhere.
-- No boat leaves the site; links are retired, not deleted. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', l, 'curator:bj' FROM (VALUES ('Shannon 37'), ('Shannon 43 (2000 on)'), ('Shannon Brendan 32'), ('Shannon Voyager 36')) z(l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = z.l AND e.merged_into IS NULL);
CREATE TEMP TABLE w (hull uuid, boat text, was text, now_ text) ON COMMIT DROP;
INSERT INTO w VALUES
  ('250ce724-f049-4210-8570-baa0717eaf3d','BOBS'' BUOYS','Shannon 33','Shannon Brendan 32'),
  ('d7735f5f-7254-465a-8fb5-56a991fbf4f8','BUMPAHS OUT','Shannon 33','Shannon Brendan 32'),
  ('21b900d6-8b3f-4fbc-8bf7-50474c68acb2','CHARGER','Shannon 33','Shannon Brendan 32'),
  ('7208c235-cc95-4ed9-9bc0-e157764da9c0','CHERRY PEPPER','Shannon 33','Shannon Brendan 32'),
  ('c1131bb7-c8a0-4992-8bcb-ccca41ad5671','FORTUNA','Shannon 33','Shannon Brendan 32'),
  ('464819e5-3175-41bb-9250-23b2b415219c','HEAVENLY MISCHIEF','Shannon 33','Shannon Brendan 32'),
  ('431a90d0-3e0b-4b9e-b9c3-bda2d47779cb','HUCK','Shannon 33','Shannon Brendan 32'),
  ('adfe0b0b-508f-4d0e-8282-2b381e8c0aa4','JUST IMAGINE','Shannon 33','Shannon 38'),
  ('188bf1d6-c18b-40ae-9c7d-b80ab5bfdd67','KATHLEEN M','Shannon 33','Shannon Brendan 32'),
  ('d33dc4af-a29f-4752-ab0d-3c447323a0fc','MERMAID','Shannon 33','Shannon Brendan 32'),
  ('bd2db6b4-f7aa-4dcf-9cef-cc679c992232','MISS JULIETTE','Shannon 33','Shannon Brendan 32'),
  ('466896ea-8066-49ae-8990-045c3fbeb16b','MISTY LYNN','Shannon 33','Shannon Brendan 32'),
  ('2c6fefb0-49f8-4f6e-8f54-d46f818f6795','NEXT ADVENTURE','Shannon 33','Shannon Brendan 32'),
  ('416bbd12-6671-409e-a03e-a3ef6d181519','PLOVER','Shannon 33','Shannon Brendan 32'),
  ('a8e4254b-f085-4b53-aa16-f48e2f1b6ba1','PURSUIT','Shannon 33','Shannon Brendan 32'),
  ('2e0bf3a4-cdb2-4033-bc3d-cb2626502211','RAPTOR','Shannon 33','Shannon Brendan 32'),
  ('97b9ac99-c472-4602-a37d-c6c3b67a30ad','RED NIGHT SKY','Shannon 33','Shannon 38'),
  ('198190f9-1696-4f50-881e-0c60c9f5a066','REEL FIN ADDICT','Shannon 33','Shannon Brendan 32'),
  ('a6cc1306-9505-4319-a8b8-fe3fc1ccf0ee','SHANNON BRENDAN','Shannon 33','Shannon Brendan 32'),
  ('2a16c925-9f20-4a3c-bdea-2441b2c0e7c4','TIGER LILY','Shannon 33','Shannon Brendan 32'),
  ('48b704d1-e136-46ec-a24b-649cfa205891','TOTAL CHAOS II','Shannon 33','Shannon Brendan 32'),
  ('4f81b723-10cf-4647-b58b-6b365383dcf1','TUMMLER','Shannon 33','Shannon Brendan 32'),
  ('9bb735cc-abd9-465a-bdc6-8d6f6a7ba84a','VINTAGE PORT','Shannon 33','Shannon Brendan 32'),
  ('fcb96518-da8a-44a1-9e90-cf411b260871','SOMEWHERE','Shannon 33 (2000 on)','Shannon 32'),
  ('b6b97052-40ef-4d03-bcdd-61a3ca09d1e4','BLUE HEAVEN','Shannon 36','Shannon Voyager 36'),
  ('ffb8348e-a652-4c71-82eb-8a62f6c29c2b','CAPTIVA','Shannon 36','Shannon Voyager 36'),
  ('42e23c94-3a9a-437d-8607-fb88e1b10be1','CHRISTINA','Shannon 36','Shannon Voyager 36'),
  ('743a2db1-1337-4396-bdc6-3ec120fbdcfb','COLD DUCK','Shannon 36','Shannon Voyager 36'),
  ('7890b71e-a3ff-423d-bc44-c26f7c9ec327','GYPSY QUEEN','Shannon 36','Shannon Voyager 36'),
  ('a8010814-3336-40aa-a358-9295c50b9fe6','GYPSY SOUL','Shannon 36','Shannon Voyager 36'),
  ('aca90203-1491-4921-991b-8ae56520d200','JADE','Shannon 36','Shannon Voyager 36'),
  ('485dc605-1e1a-4f09-9026-c42e9f42f836','MISCHIEF','Shannon 36','Shannon Voyager 36'),
  ('5ec0c097-2d2c-46ed-9eb4-90495be79c09','MOBIUS','Shannon 36','Shannon Voyager 36'),
  ('3fcf0527-d887-489a-841c-9d5840afc6be','NICKOLENE','Shannon 36','Shannon Voyager 36'),
  ('a84f8f74-e4e2-4426-b2d9-ebfc42c1e4ee','NORTH STAR','Shannon 36','Shannon Voyager 36'),
  ('44d74957-364f-40b2-8323-2e72e8889e80','ALKAID','Shannon 38','Shannon 37'),
  ('1db5a7ed-e76b-46d4-98df-9621cbad5e57','BELLA SERA','Shannon 38','Shannon 37'),
  ('f867450a-d6eb-49bc-a0e5-4682efffd4aa','BETTY STABRITE','Shannon 38','Shannon 37'),
  ('7e3be1b2-8707-4fbd-b196-b6b54baf4037','DULCINEA','Shannon 38','Shannon 37'),
  ('c6798307-d9c6-4313-bbd8-789683cd013f','GANNET','Shannon 38','Shannon 37'),
  ('f1a75b37-e587-4b16-8b80-c25209cb27c1','LANDFALL','Shannon 38','Shannon 37'),
  ('9ea94fe9-6615-4593-b3d4-26523304a034','QUERENCIA','Shannon 38','Shannon 37'),
  ('154289b2-0dff-424f-8dc5-d6e1a80f4c2d','SILK','Shannon 38','Shannon 37'),
  ('1e04fabe-35bc-4965-b891-aab3afca0742','SUM MOR','Shannon 38','Shannon 37'),
  ('9858b5ad-fb1d-45bc-a697-460e5185fa09','TANSTAAFL','Shannon 38','Shannon 37'),
  ('a1463597-aaeb-4da7-b29e-d3541e89b9f0','WANDARING WIINIE','Shannon 38','Shannon 37'),
  ('6f66b11c-283b-44b0-8aae-df5ca77f72a8','WINGS','Shannon 38','Shannon 37'),
  ('5ff17087-68a8-4fc2-acff-a6b88ff05dae','PUCK','Shannon 42','Shannon 38'),
  ('6ee40fae-8a8e-48ca-8252-392c68e1a831','AFRODESIA','Shannon 44','Shannon 43'),
  ('c1649918-6c91-452a-87da-7e8e76b31281','CELEBRATION','Shannon 44','Shannon 43'),
  ('f26e3f21-3971-429c-a424-5b9965f8958e','ISABELLA II','Shannon 44','Shannon 43'),
  ('5252d829-5e09-49c8-884b-632a000e1846','L''ORANGE','Shannon 44','Shannon 43'),
  ('097d28a1-2732-4d16-bc97-8fdaf1a02977','SQUANDO','Shannon 44','Shannon 43'),
  ('b9c13cb8-5e82-446d-a2c3-11bc01e298c3','GLORY','Shannon 44 (2000 on)','Shannon 43 (2000 on)'),
  ('8d9d1024-62ac-4d77-ae5d-d7e27ad92596','HUCK','Shannon 44 (2000 on)','Shannon 43 (2000 on)'),
  ('5c52c914-76bd-4ca1-a5af-60533d4b59ba','JOSEPHINE','Shannon 44 (2000 on)','Shannon 43 (2000 on)'),
  ('d2dc6ca1-e8f5-41ee-9a9f-d33a5c5a7e54','SOLSTICE','Shannon 44 (2000 on)','Shannon 43 (2000 on)'),
  ('953a579a-5270-4b2e-8498-197840670690','CARIBBEAN FLIER','Shannon 46','Shannon 51'),
  ('57d361dc-6f59-4d48-ba42-5c143e68e10f','REBEL YELL','Shannon 46','Shannon 51'),
  ('2c8a445c-406c-4d2c-88dc-0037c02b8024','SERENITY','Shannon 48','Shannon 47/52'),
  ('66dac162-cd74-46f1-afa7-b3bd8b687e66','GLORY','Shannon 51 (2000 on)','Shannon 47/52'),
  ('7f6862a8-2fd6-4c30-98b8-3aa4468a58c7','SATORI','Shannon 51 (2000 on)','Shannon 47/52'),
  ('cae93ca5-76e6-45f0-9d2a-9d23c78d32a7','Conmara','Shannon Aegean 51','Shannon 51');
CREATE TEMP TABLE c ON COMMIT DROP AS
SELECT e.label, e.entity_id AS id FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label IN (SELECT was FROM w UNION SELECT now_ FROM w);
CREATE TEMP TABLE p ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Walt Schulz' AND merged_into IS NULL) AS walt;
DO $$ BEGIN
  IF (SELECT count(*) FROM w) <> 63 OR (SELECT count(DISTINCT hull) FROM w) <> 63 THEN RAISE EXCEPTION 'the list is not 63 boats'; END IF;
  IF (SELECT count(*) FROM c) <> (SELECT count(*) FROM (SELECT was FROM w UNION SELECT now_ FROM w) z) THEN RAISE EXCEPTION 'a class is missing or doubled'; END IF;
  IF EXISTS (SELECT 1 FROM p WHERE num_nulls(yard, walt) > 0) THEN RAISE EXCEPTION 'Shannon Yachts or Walt Schulz is missing'; END IF;
  IF EXISTS (SELECT 1 FROM w LEFT JOIN core.entity e ON e.entity_id = w.hull AND e.merged_into IS NULL WHERE e.label IS NULL OR NOT starts_with(e.label, w.boat || ' (')) THEN RAISE EXCEPTION 'a boat is not who the list says'; END IF;
END $$;

-- 1. the new classes: builder, designer, figures
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), n
  FROM p, c, LATERAL (VALUES (p.walt, c.id, 'designed', 'Shannon history: Walt Schulz designed every Shannon'), (c.id, p.yard, 'built_by', 'build counts from Bill Ramos, Shannon Boat Company, Dec 15 2026')) z(f, t, rel, n)
 WHERE c.label IN ('Shannon 37', 'Shannon 43 (2000 on)', 'Shannon Brendan 32', 'Shannon Voyager 36')
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT c.id, a, to_jsonb(v), 'computed', 'class_proxy', 'curator:bj', 'curator', 'proxy', 'accepted', 'curator:bj', now(), now(), 'median of the boats registered with the U.S. Coast Guard'
  FROM c JOIN LATERAL (SELECT round(percentile_cont(0.5) WITHIN GROUP (ORDER BY u.length_ft)::numeric, 1) AS l, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY u.breadth_ft)::numeric, 1) AS b
         FROM w JOIN core.claim k ON k.entity_id = w.hull AND k.attribute = 'official_number' AND k.recorded_to IS NULL AND k.status = 'accepted'
         JOIN bronze.uscg_vessel u ON u.official_number = k.value_text AND u.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) WHERE w.now_ = c.label) m ON true
  CROSS JOIN LATERAL (VALUES ('loa_ft', m.l), ('beam_ft', m.b)) z(a, v)
 WHERE c.label IN ('Shannon 37', 'Shannon Brendan 32', 'Shannon Voyager 36') AND v IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT c.id, 'vessel_type', '"power"'::jsonb, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'one of Shannon''s power models (Bill Ramos, Shannon Boat Company, Dec 15 2026)'
  FROM c WHERE c.label IN ('Shannon Brendan 32', 'Shannon Voyager 36') AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = 'vessel_type' AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, multi_valued, note)
SELECT t.id, k.attribute, k.value, k.valid_period, k.source_id, k.locator, k.evidence_type, k.basis, 'curator:bj', k.asserted_kind, k.confidence, 'accepted', 'curator:bj', now(), now(), k.multi_valued,
       coalesce(k.note || ' · ', '') || 'copied from Shannon 43'
  FROM c t, c o, core.claim k WHERE t.label = 'Shannon 43 (2000 on)' AND o.label = 'Shannon 43' AND k.entity_id = o.id AND k.recorded_to IS NULL AND k.status = 'accepted'
   AND k.attribute NOT IN ('design_era', 'hulls_built')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = t.id AND x.attribute = k.attribute AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT id, 'design_era', to_jsonb('modern'::text), daterange(current_date, NULL), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'the 2000-on version of Shannon 43'
  FROM c WHERE label = 'Shannon 43 (2000 on)' AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = 'design_era' AND x.recorded_to IS NULL);

-- 2. the boats that move
CREATE TEMP TABLE mv ON COMMIT DROP AS
SELECT r.rel_id, w.*, n.id AS new_id, r.source_id, r.locator
  FROM w JOIN c o ON o.label = w.was JOIN c n ON n.label = w.now_
  JOIN core.relationship r ON r.from_entity = w.hull AND r.to_entity = o.id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted';
DO $$ BEGIN
  IF (SELECT count(*) FROM mv) NOT IN (0, 63) THEN RAISE EXCEPTION 'expected 63 links to change, or none: %', (SELECT count(*) FROM mv); END IF;
END $$;
UPDATE core.relationship r SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(),
       decision_reason = format('a %s, not a %s: she had been filed by length (BJ saw the list, Dec 15 2026)', replace(mv.now_, ' (2000 on)', ''), replace(mv.was, ' (2000 on)', '')) FROM mv WHERE r.rel_id = mv.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, new_id, 'instance_of_design', source_id, locator, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       CASE boat WHEN 'FORTUNA' THEN 'class read from her size and year; no hull number' WHEN 'PURSUIT' THEN 'class read from her size and year; no hull number'
                 WHEN 'PUCK' THEN 'class read from her number, 76, and her year, 1982' ELSE 'class read from her hull number' END
  FROM mv WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = new_id AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL AND x.status = 'accepted');
UPDATE core.entity e SET label = mv.boat || ' (' || replace(mv.now_, ' (2000 on)', '') || regexp_replace(substr(e.label, length(mv.boat) + 3), '^(design to choose|' || replace(mv.was, ' (2000 on)', '') || ')', '')
  FROM mv WHERE e.entity_id = mv.hull;

-- 3. the registry's length groups, so the next import files them right
UPDATE ref.design_cluster g SET design_id = c.id, model_name = c.label, status = z.st, year_min = z.y0, year_max = z.y1, decided_by = 'curator:bj', decided_at = now()
  FROM (VALUES (32, 'Shannon 32', 'sail', 2000, 9999), (33, 'Shannon Brendan 32', 'power', 0, 1999), (36, 'Shannon Voyager 36', 'power', 0, 9999), (44, 'Shannon 43', 'sail', 0, 9999), (48, 'Shannon 47/52', 'sail', 0, 9999)) z(ft, label, st, y0, y1)
  JOIN c ON c.label = z.label WHERE g.builder = 'Shannon Yachts' AND g.length_ft = z.ft AND (g.design_id IS DISTINCT FROM c.id OR g.year_max IS DISTINCT FROM z.y1 OR g.year_min IS DISTINCT FROM z.y0);

SELECT (SELECT count(*) FROM mv) AS moved;
SELECT c.label AS class, count(h.*) AS boats, string_agg(split_part(h.label, ' (', 1), ', ' ORDER BY h.label) AS names
  FROM c LEFT JOIN core.relationship r ON r.to_entity = c.id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
  LEFT JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL GROUP BY 1 ORDER BY 1;
SELECT c.label, k.attribute, k.value_text FROM c JOIN core.claim k ON k.entity_id = c.id AND k.recorded_to IS NULL WHERE c.label IN ('Shannon 37', 'Shannon Brendan 32', 'Shannon Voyager 36') ORDER BY 1, 2;
SELECT e.label FROM w JOIN core.entity e ON e.entity_id = w.hull ORDER BY 1;
COMMIT;
