-- The Nala Project: migration 4 — gold read model (ER-style views) and the Apache AGE graph
-- Gold is never written directly: it is computed from accepted, currently-believed claims/relationships.

-- Currently believed + accepted + valid today
CREATE VIEW gold.claim_current AS
SELECT c.*
  FROM core.claim c
  JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
 WHERE c.status = 'accepted' AND c.recorded_to IS NULL AND c.valid_period @> current_date;

CREATE VIEW gold.relationship_current AS
SELECT r.*
  FROM core.relationship r
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL AND r.valid_period @> current_date;

-- Parties: people and firms (naval architects, builders, yards, brokers, museums…)
CREATE VIEW gold.party AS
SELECT e.entity_id, e.label,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_name')   AS name,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_kind')   AS kind,
       max(c.value_text) FILTER (WHERE c.attribute = 'party_status') AS status,
       max(c.value_text) FILTER (WHERE c.attribute = 'born_on')      AS born_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'died_on')      AS died_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'founded_on')   AS founded_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'closed_on')    AS closed_on,
       max(c.value_text) FILTER (WHERE c.attribute = 'location')     AS location,
       max(c.value_text) FILTER (WHERE c.attribute = 'website')      AS website,
       string_agg(DISTINCT c.value_text, ', ') FILTER (WHERE c.attribute = 'party_role') AS roles
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'party' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

CREATE VIEW gold.design AS
SELECT e.entity_id, e.label,
       max(c.value_text) FILTER (WHERE c.attribute = 'design_name')   AS design_name,
       max(c.value_text) FILTER (WHERE c.attribute = 'design_number') AS design_number,
       max(c.value_num)  FILTER (WHERE c.attribute = 'design_year')   AS design_year,
       max(c.value_text) FILTER (WHERE c.attribute = 'mark')          AS mark,
       max(c.value_text) FILTER (WHERE c.attribute = 'brand')         AS brand,
       max(c.value_num)  FILTER (WHERE c.attribute = 'hulls_built')   AS hulls_built,
       (SELECT string_agg(p.name || COALESCE(' (' || r.role || ')', ''), '; ')
          FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.from_entity
         WHERE r.to_entity = e.entity_id AND r.rel_type = 'designed') AS designers
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

-- Hulls: the classic ER "hull" table, now a projection with sailing ratios and the business rules
CREATE VIEW gold.hull AS
WITH h AS (
  SELECT e.entity_id, e.label,
         max(c.value_text) FILTER (WHERE c.attribute = 'name')            AS name,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_type')      AS build_type,
         max(c.value_num)  FILTER (WHERE c.attribute = 'year_built')      AS year_built,
         max(c.value_text) FILTER (WHERE c.attribute = 'launched_on')     AS launched_on,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_country')   AS build_country,
         max(c.value_text) FILTER (WHERE c.attribute = 'build_area')      AS build_area,
         max(c.value_text) FILTER (WHERE c.attribute = 'rig')             AS rig,
         max(c.value_text) FILTER (WHERE c.attribute = 'keel_type')       AS keel_type,
         max(c.value_text) FILTER (WHERE c.attribute = 'hull_material')   AS hull_material,
         max(c.value_num)  FILTER (WHERE c.attribute = 'loa_ft')          AS loa_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'lwl_ft')          AS lwl_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'beam_ft')         AS beam_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'draft_min_ft')    AS draft_min_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'draft_max_ft')    AS draft_max_ft,
         max(c.value_num)  FILTER (WHERE c.attribute = 'displacement_lb') AS displacement_lb,
         max(c.value_num)  FILTER (WHERE c.attribute = 'ballast_lb')      AS ballast_lb,
         max(c.value_num)  FILTER (WHERE c.attribute = 'sail_area_sqft')  AS sail_area_sqft,
         max(c.value_text) FILTER (WHERE c.attribute = 'home_port')       AS home_port,
         max(c.value_num)  FILTER (WHERE c.attribute = 'admission_tier')  AS admission_tier,
         max(c.value_text) FILTER (WHERE c.attribute = 'admission_status') AS admission_status,
         max(c.value_text) FILTER (WHERE c.attribute = 'restoration_level') AS restoration_level,
         string_agg(DISTINCT c.value_text, '; ') FILTER (WHERE c.attribute = 'construction_detail') AS construction_detail
    FROM core.entity e
    LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
   WHERE e.entity_type = 'hull' AND e.merged_into IS NULL
   GROUP BY e.entity_id, e.label
)
SELECT h.*,
       d.design_name, d.mark, d.brand, d.designers,
       (SELECT string_agg(p.name, '; ') FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.to_entity
         WHERE r.from_entity = h.entity_id AND r.rel_type = 'hull_built_by') AS builders,
       -- sailing ratios (SPECS_AND_RATINGS)
       round(1.34 * sqrt(h.lwl_ft), 2)                                              AS hull_speed_kn,
       round((h.displacement_lb / 2240.0) / power(h.lwl_ft / 100.0, 3))             AS d_l,
       round(h.sail_area_sqft / power(h.displacement_lb / 64.0, 2.0/3), 1)          AS sa_d,
       round(h.beam_ft / power(h.displacement_lb / 64.0, 1.0/3), 2)                 AS csf,
       round(h.displacement_lb / (0.65 * (0.7*h.lwl_ft + 0.3*h.loa_ft) * power(h.beam_ft, 4.0/3)), 1) AS comfort_ratio,
       -- business rules
       COALESCE(oo.rank, orr.rank)                                                  AS origin_rank,     -- decision 30
       NOT (h.build_country = 'CN' OR (h.build_country = 'HK' AND COALESCE(h.year_built, 9999) >= 1997)) AS origin_in_scope, -- decisions 7, 29
       (bb.brand IS NOT NULL)                                                       AS banned_brand      -- decision 23
  FROM h
  LEFT JOIN LATERAL (SELECT r.to_entity FROM gold.relationship_current r
                      WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' LIMIT 1) di ON true
  LEFT JOIN gold.design d ON d.entity_id = di.to_entity
  LEFT JOIN ref.origin_override oo ON oo.brand = d.brand
  LEFT JOIN LATERAL (SELECT min(o.rank) AS rank FROM ref.origin_region o
                      WHERE COALESCE(h.build_area, h.build_country) = ANY (o.areas)
                         OR h.build_country = ANY (o.areas)) orr ON true
  LEFT JOIN ref.banned_brand bb ON bb.brand = d.brand;

CREATE VIEW gold.listing AS
SELECT e.entity_id, e.label,
       (array_agg(c.value) FILTER (WHERE c.attribute = 'ask_price'))[1] AS ask_price,
       max(c.value_text) FILTER (WHERE c.attribute = 'listing_status') AS listing_status,
       max(c.value_text) FILTER (WHERE c.attribute = 'location')       AS location,
       max(c.value_text) FILTER (WHERE c.attribute = 'restriction')    AS restriction,
       (SELECT hh.name FROM gold.relationship_current r JOIN gold.hull hh ON hh.entity_id = r.to_entity
         WHERE r.from_entity = e.entity_id AND r.rel_type = 'listing_of' LIMIT 1) AS hull_name,
       (SELECT string_agg(p.name, '; ') FROM gold.relationship_current r JOIN gold.party p ON p.entity_id = r.to_entity
         WHERE r.from_entity = e.entity_id AND r.rel_type = 'listed_by') AS brokers
  FROM core.entity e
  LEFT JOIN gold.claim_current c ON c.entity_id = e.entity_id
 WHERE e.entity_type = 'listing' AND e.merged_into IS NULL
 GROUP BY e.entity_id, e.label;

-- Lineage: who worked where, who designed what (human-readable edges)
CREATE VIEW gold.lineage AS
SELECT r.rel_id, fe.label AS from_label, r.rel_type, r.role, te.label AS to_label,
       lower(r.valid_period) AS valid_from, upper(r.valid_period) AS valid_to, r.confidence
  FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity
  JOIN core.entity te ON te.entity_id = r.to_entity
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL;

-- Curator queue: everything waiting for Bernard (CURATION_USE_CASES)
CREATE VIEW gold.curator_queue AS
SELECT 'claim' AS item, c.claim_id AS id, e.label, c.attribute AS what, c.value_text AS value,
       c.confidence, c.evidence_type, c.locator, s.tag AS source, c.recorded_from AS since,
       (SELECT count(*) FROM core.claim o
         WHERE o.entity_id = c.entity_id AND o.attribute = c.attribute AND o.claim_id <> c.claim_id
           AND o.recorded_to IS NULL AND o.status IN ('proposed','accepted','disputed')
           AND o.valid_period && c.valid_period AND o.value <> c.value AND NOT c.multi_valued) AS conflicts
  FROM core.claim c
  JOIN core.entity e ON e.entity_id = c.entity_id
  LEFT JOIN bronze.source s ON s.source_id = c.source_id
 WHERE c.recorded_to IS NULL AND c.status IN ('proposed','disputed')
UNION ALL
SELECT 'relationship', r.rel_id, fe.label, r.rel_type || COALESCE(' (' || r.role || ')', ''), te.label,
       r.confidence, NULL, r.locator, s.tag, r.recorded_from, 0
  FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity
  JOIN core.entity te ON te.entity_id = r.to_entity
  LEFT JOIN bronze.source s ON s.source_id = r.source_id
 WHERE r.recorded_to IS NULL AND r.status IN ('proposed','disputed');

-- ---------------------------------------------------------------------------
-- Apache AGE graph "nala": rebuilt from gold (derived data, safe to drop and recreate)
-- ---------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS age;

CREATE FUNCTION core.rebuild_graph() RETURNS text
LANGUAGE plpgsql
SET search_path = ag_catalog, core, public
AS $fn$
DECLARE r record; nv int := 0; ne int := 0;
BEGIN
  IF EXISTS (SELECT 1 FROM ag_catalog.ag_graph WHERE name = 'nala') THEN
    PERFORM ag_catalog.drop_graph('nala', true);
  END IF;
  PERFORM ag_catalog.create_graph('nala');
  FOR r IN SELECT entity_id, entity_type, label FROM core.entity WHERE merged_into IS NULL LOOP
    EXECUTE format($q$SELECT * FROM ag_catalog.cypher('nala', $c$ CREATE (:%s {id: %s, label: %s}) $c$) AS (v ag_catalog.agtype)$q$,
                   initcap(replace(r.entity_type, '_', '')), to_json(r.entity_id::text)::text, to_json(r.label)::text);
    nv := nv + 1;
  END LOOP;
  FOR r IN SELECT from_entity, to_entity, rel_type, COALESCE(role, '') AS role FROM gold.relationship_current LOOP
    EXECUTE format($q$SELECT * FROM ag_catalog.cypher('nala', $c$ MATCH (a {id: %s}), (b {id: %s}) CREATE (a)-[:%s {role: %s}]->(b) $c$) AS (e ag_catalog.agtype)$q$,
                   to_json(r.from_entity::text)::text, to_json(r.to_entity::text)::text, upper(r.rel_type), to_json(r.role)::text);
    ne := ne + 1;
  END LOOP;
  INSERT INTO core.change_log (event_type, actor, actor_kind, payload)
  VALUES ('graph_rebuilt', current_user, 'system', jsonb_build_object('vertices', nv, 'edges', ne));
  RETURN format('graph nala rebuilt: %s vertices, %s edges', nv, ne);
END $fn$;
