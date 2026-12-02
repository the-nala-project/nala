-- The Nala Project: migration 74 — Classic Motor Sailors (BJ Dec 2 2026): a third kind of class beside sail and power, "up to
-- 2010", with sail attributes plus power ones, "esp re: propulsion; most but not all have two engines; without two engines it
-- needs to be explicitly called a motor sailor". vessel_type = 'motorsailer' on the design. Trawlers come later, in power.
-- BJ named Nautor, Cape Dory and Shannon; the model list below is Claude's, read from the sources cited, for BJ to check
-- (decided_by migration:74). Undo a class: retire its vessel_type claim.

CREATE FUNCTION gold.design_kind(p_design uuid) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT coalesce((SELECT c.value_text FROM core.claim c WHERE c.entity_id = p_design AND c.attribute = 'vessel_type'
                      AND c.value_text IN ('power', 'motorsailer') AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1), 'sail')
$$;

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('motorsailer_basis', '{design}', 'text', NULL, false, 'why the class counts as a motor sailer: two engines, or a source that calls it one (migration 74)')
ON CONFLICT (attribute) DO NOTHING;
-- a class can carry its standard engine
UPDATE core.attribute_def SET entity_types = entity_types || '{design}'
 WHERE attribute IN ('engine_make', 'engine_model', 'engine_hp', 'engine_fuel') AND NOT 'design' = ANY (entity_types);

-- The 1999 split leaves motor sailers alone; theirs is after 2010:  gold.split_modern(2011, 'rule:2010-motorsailer')
DO $do$
DECLARE src text := pg_get_functiondef('gold.split_modern(int,text)'::regprocedure); was text := 'WHERE NOT gold.is_modern(x.entity_id)';
BEGIN
  IF (length(src) - length(replace(src, was, ''))) / length(was) <> 1 THEN RAISE EXCEPTION 'split_modern: expected one %', was; END IF;
  EXECUTE replace(src, was, was || ' AND (gold.design_kind(x.entity_id) = ''motorsailer'') = (p_cut = 2011)');
END $do$;

-- State of the Fleet counts them as their own kind
DO $do$
DECLARE src text := pg_get_viewdef('gold.fleet_census_live'::regclass); new text;
BEGIN
  new := regexp_replace(src, 'CASE\s+WHEN \(?EXISTS.*?ELSE ''sail''::text\s+END AS kind', 'gold.design_kind(g.design_id) AS kind');
  IF new = src THEN RAISE EXCEPTION 'fleet_census_live: kind not found'; END IF;
  EXECUTE 'CREATE OR REPLACE VIEW gold.fleet_census_live AS ' || new;
END $do$;

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Clive Dent', 'migration:74'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label ~ '^Clive (M\. )?Dent$' AND merged_into IS NULL);

CREATE TEMP TABLE ms (label text, brand text, builder text, designer text, url text, title text, publisher text, kind text, facts jsonb) ON COMMIT DROP;
INSERT INTO ms VALUES
 ('Nautor 39', 'Nautor', 'Nautor''s Swan', 'Sparkman & Stephens', 'https://en.wikipedia.org/wiki/Nautor_39', 'Nautor 39 (Wikipedia)', 'Wikipedia', 'press',
  '{"design_year":1977,"hulls_built":4,"loa_ft":39.21,"lwl_ft":31.0,"beam_ft":13.16,"draft_max_ft":5.58,"displacement_lb":28660,"ballast_lb":9039,"sail_area_sqft":793,"rig":"ketch","engine_count":1,"engine_make":"Perkins","engine_hp":73,"engine_fuel":"diesel","fuel_gal":243,"water_gal":297,"motorsailer_basis":"one engine; her source says she was designed as a motorsailer"}'),
 ('Nautor 43', 'Nautor', 'Nautor''s Swan', 'Sparkman & Stephens', 'https://en.wikipedia.org/wiki/Nautor_43', 'Nautor 43 (Wikipedia)', 'Wikipedia', 'press',
  '{"design_year":1976,"hulls_built":24,"loa_ft":42.75,"lwl_ft":31.42,"beam_ft":13.78,"draft_max_ft":5.0,"displacement_lb":31967,"ballast_lb":9040,"sail_area_sqft":832,"rig":"ketch","engine_count":1,"engine_make":"Perkins","engine_model":"4-236","engine_hp":75,"engine_fuel":"diesel","fuel_gal":290,"water_gal":264,"motorsailer_basis":"one engine; listed as a motorsailer in the Nautor''s Swan models table and by Good Old Boat (her own Wikipedia article says cruiser)"}'),
 ('Nautor 50', 'Nautor', 'Nautor''s Swan', 'Sparkman & Stephens', 'https://en.wikipedia.org/wiki/Nautor_50', 'Nautor 50 (Wikipedia)', 'Wikipedia', 'press',
  '{"design_year":1976,"hulls_built":9,"loa_ft":49.7,"lwl_ft":37.5,"beam_ft":15.09,"draft_max_ft":5.58,"displacement_lb":50926,"sail_area_sqft":1112,"rig":"ketch","engine_count":1,"engine_make":"Perkins","engine_hp":115,"engine_fuel":"diesel","fuel_gal":470,"water_gal":523,"motorsailer_basis":"one engine; her source says she was designed as a motorsailer"}'),
 ('Cape Dory 300 MS', 'Cape Dory', 'Cape Dory Yachts', 'Clive Dent', 'https://www.practical-sailor.com/sailboat-reviews/cape-dory-ms300-used-boat-review/', 'Cape Dory MS300 used boat review', 'Practical Sailor', 'press',
  '{"design_year":1985,"hulls_built":47,"loa_ft":29.85,"lwl_ft":26.5,"beam_ft":11.42,"draft_max_ft":3.92,"displacement_lb":11500,"ballast_lb":4500,"sail_area_sqft":442,"rig":"sloop","engine_count":1,"engine_make":"Westerbeke","engine_model":"W-46","engine_hp":46,"engine_fuel":"diesel","fuel_gal":50,"water_gal":75,"motorsailer_basis":"one engine; sold as a motorsailer (the MS in her name), and Practical Sailor calls her one"}'),
 ('Shannon 52', 'Shannon', 'Shannon Yachts', 'Walt Schulz', 'https://www.denisonyachtsales.com/yachts-for-sale/roam-52-shannon', 'Roam, 2010 Shannon 52 RDP (Denison listing)', 'Denison Yachting', 'broker',
  '{"draft_min_ft":5.58,"draft_max_ft":9.58,"beam_ft":14.25,"displacement_lb":44000,"rig":"ketch","engine_count":2,"engine_make":"Yanmar","engine_model":"4JH4-TE","engine_hp":75,"engine_fuel":"diesel","fuel_gal":260,"water_gal":180,"motorsailer_basis":"two engines: the raised-deck pilothouse 52 RDP, whose twin engines were an option; figures are from the one listing read"}'),
 ('Shannon 53 HPS', 'Shannon', 'Shannon Yachts', 'Walt Schulz', 'https://soundingsonline.com/?p=32034', 'What makes a good motorsailer? (Walt Schulz)', 'Soundings', 'press',
  '{"engine_fuel":"diesel","motorsailer_basis":"offered with two 110-hp engines or one of 200 hp; her designer chose the name Hybrid Power Sailer over motorsailer"}');

INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'MS-' || row_number() OVER (ORDER BY url), kind, url, title, publisher, CASE WHEN publisher = 'Wikipedia' THEN 'GREEN_LICENSED' ELSE 'YELLOW_OK' END, now()
  FROM ms WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = ms.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', label, 'migration:74' FROM ms
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label = ms.label);

CREATE TEMP TABLE ms_id ON COMMIT DROP AS
SELECT m.*, e.entity_id AS did, (SELECT source_id FROM bronze.source b WHERE b.url = m.url ORDER BY 1 LIMIT 1) AS src
  FROM ms m JOIN core.entity e ON e.entity_type = 'design' AND e.merged_into IS NULL AND e.label = m.label;

-- no longer "modern": the 1999 rule does not apply to motor sailers
UPDATE core.claim SET recorded_to = now()
 WHERE attribute = 'design_era' AND value_text = 'modern' AND recorded_to IS NULL AND entity_id IN (SELECT did FROM ms_id);
-- a vessel_type already on file gives way
UPDATE core.claim SET recorded_to = now()
 WHERE attribute = 'vessel_type' AND value_text <> 'motorsailer' AND recorded_to IS NULL AND entity_id IN (SELECT did FROM ms_id);

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT i.did, f.key, f.value, CASE WHEN i.kind = 'broker' THEN 'broker_claimed' ELSE 'designed' END, 'migration:74', 'curator',
       CASE WHEN i.kind = 'broker' THEN 'broker_claimed' ELSE 'single_source' END, 'accepted',
       'migration:74', now(), 'Classic Motor Sailors (BJ Dec 2 2026); model list for BJ to check', now(), i.src
  FROM ms_id i CROSS JOIN LATERAL jsonb_each(i.facts || jsonb_build_object('design_name', i.label, 'brand', i.brand,
         'vessel_type', 'motorsailer', 'hull_material', 'Fiberglass')) f
 WHERE NOT (i.label = 'Shannon 53 HPS' AND f.key = 'hull_material')   -- not stated by its source
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = i.did AND c.attribute = f.key AND c.recorded_to IS NULL AND c.status = 'accepted');

INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status,
                               decided_by, decided_at, source_id)
SELECT r.f, r.t, r.rel, '(,)', 'migration:74', 'curator', 'single_source', 'accepted', 'migration:74', now(), r.src
  FROM (SELECT i.did AS f, b.entity_id AS t, 'built_by' AS rel, i.src FROM ms_id i
          JOIN core.entity b ON b.entity_type = 'party' AND b.label = i.builder AND b.merged_into IS NULL
        UNION ALL
        SELECT d.entity_id, i.did, 'designed', i.src FROM ms_id i
          JOIN core.entity d ON d.entity_type = 'party' AND d.merged_into IS NULL
           AND (d.label = i.designer OR (i.designer = 'Clive Dent' AND d.label = 'Clive M. Dent'))) r
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = r.f AND x.to_entity = r.t AND x.rel_type = r.rel
                     AND x.recorded_to IS NULL AND x.status <> 'rejected');
