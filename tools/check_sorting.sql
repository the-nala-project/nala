SET statement_timeout='200s';
WITH on_ AS MATERIALIZED (SELECT DISTINCT ON (entity_id) entity_id, regexp_replace(value_text,'\D','','g') AS num FROM core.claim WHERE attribute='official_number' AND status='accepted' AND recorded_to IS NULL ORDER BY entity_id, claim_id DESC),
h AS MATERIALIZED (
 SELECT r.from_entity AS hull, regexp_replace(d.label,' \(2000 on\)$','') AS design, r.decided_by, b.builder_party AS yard, v.build_year::int AS y, v.length_ft::numeric AS l, v.breadth_ft::numeric AS w, gold.design_kind(r.to_entity) AS kind
 FROM core.relationship r JOIN core.entity d ON d.entity_id=r.to_entity
 JOIN on_ o ON o.entity_id=r.from_entity JOIN bronze.uscg_vessel v ON regexp_replace(v.official_number::text,'\D','','g')=o.num
 JOIN LATERAL (SELECT to_entity AS builder_party FROM core.relationship x WHERE x.from_entity=r.from_entity AND x.rel_type='hull_built_by' AND x.status='accepted' AND x.recorded_to IS NULL LIMIT 1) b ON true
 WHERE r.rel_type='instance_of_design' AND r.status='accepted' AND r.recorded_to IS NULL AND v.length_ft IS NOT NULL AND v.breadth_ft IS NOT NULL AND v.build_year IS NOT NULL),
n AS MATERIALIZED (
 SELECT a.hull, a.design, a.decided_by, a.kind, b.design AS guess, count(*) AS c
 FROM h a JOIN h b ON b.yard=a.yard AND b.hull<>a.hull AND abs(a.l-b.l)<=0.3 AND abs(a.w-b.w)<=0.3 AND abs(a.y-b.y)<=4
 GROUP BY 1,2,3,4,5),
s AS MATERIALIZED (SELECT hull, design, decided_by, kind, sum(c) AS tot, max(c) AS top, (array_agg(guess ORDER BY c DESC, guess))[1] AS guess FROM n GROUP BY 1,2,3,4),
z AS (SELECT h.decided_by, h.kind, CASE WHEN s.hull IS NULL THEN 'D no look-alikes' WHEN s.tot>=3 AND s.top>=0.95*s.tot THEN 'A clear (3+, 95% agree)' WHEN s.top>=0.95*s.tot THEN 'B few look-alikes' ELSE 'C look-alikes disagree' END AS tier, (s.guess=h.design) AS ok FROM h LEFT JOIN s USING (hull))
SELECT CASE WHEN decided_by='curator:bj' THEN 'BJ decided' ELSE 'rule decided' END AS who, tier, count(*) AS boats, count(*) FILTER (WHERE ok) AS right, round(100.0*count(*) FILTER (WHERE ok)/count(*),1) AS pct FROM z GROUP BY GROUPING SETS ((1,2)) ORDER BY 1,2;
