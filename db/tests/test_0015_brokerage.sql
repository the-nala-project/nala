\set ON_ERROR_STOP on
\i migrations/20261126000015_brokerage_view.sql
CREATE TEMP TABLE t AS WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES ('party','Test Brokerage'),('listing','L1'),('listing','L2') RETURNING entity_id,label) SELECT * FROM e;
INSERT INTO core.claim (entity_id, attribute, value, valid_period) SELECT entity_id,a,v::jsonb,'(,)' FROM t JOIN (VALUES
 ('Test Brokerage','party_name','"Test Brokerage"'),('Test Brokerage','party_role','"brokerage"'),
 ('L1','listing_status','"active"'),('L1','ask_price','{"amount":"189384.50","currency":"USD"}'),
 ('L2','listing_status','"active"'),('L2','ask_price','{"amount":"30000.00","currency":"USD"}')) x(l,a,v) ON x.l=t.label;
SELECT count(*) FROM (SELECT core.decide_claim(claim_id,'accepted','curator:bj','test') FROM core.claim WHERE status='proposed' AND entity_id IN (SELECT entity_id FROM t)) s;
INSERT INTO core.relationship (from_entity,to_entity,rel_type,status) SELECT l.entity_id,b.entity_id,'listed_by','accepted' FROM t l, t b WHERE l.label LIKE 'L%' AND b.label='Test Brokerage';
SELECT name, listings, active, sold, lowest_ask, highest_ask FROM gold.brokerage WHERE name='Test Brokerage';
