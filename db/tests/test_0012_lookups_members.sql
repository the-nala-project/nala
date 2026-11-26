-- Run inside BEGIN ... ROLLBACK (db/tests/run_one.sh). Checks migration 12.
\set ON_ERROR_STOP on
\i migrations/20261126000012_lookups_and_members.sql
\echo '== boat-world lookups'
CREATE TEMP TABLE t AS
WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES ('party','Chuck Paine'),('party','Hinckley'),('party','Royal Yacht Club X'),('party','Marina Y')
           RETURNING entity_id, label) SELECT * FROM e;
INSERT INTO core.claim (entity_id, attribute, value)
SELECT entity_id, a, v::jsonb FROM t JOIN (VALUES
 ('Chuck Paine','party_name','"Chuck Paine"'),('Chuck Paine','party_role','"naval_architect"'),
 ('Hinckley','party_name','"Hinckley"'),('Hinckley','party_role','"builder"'),('Hinckley','party_role','"yard"'),('Hinckley','party_role','"marina"'),
 ('Hinckley','slips','120'),
 ('Royal Yacht Club X','party_name','"Royal Yacht Club X"'),('Royal Yacht Club X','party_role','"yacht_club"'),
 ('Marina Y','party_name','"Marina Y"'),('Marina Y','party_role','"marina"')) x(l,a,v) ON x.l = t.label;
SELECT count(*) AS accepted FROM (SELECT core.decide_claim(claim_id,'accepted','curator:bj','test') FROM core.claim WHERE status='proposed') s;
SELECT name, aliases FROM gold.naval_architect;
SELECT name, aliases FROM gold.builder;
SELECT name FROM gold.yacht_club;
SELECT name, slips FROM gold.marina ORDER BY name;
\echo '-- unknown role refused:'
DO $$ BEGIN
  INSERT INTO core.claim (entity_id, attribute, value) SELECT entity_id,'party_role','"pirate"' FROM t LIMIT 1;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM LIKE 'guard missing' THEN RAISE; END IF; RAISE NOTICE 'PASS: %', SQLERRM;
END $$;
\echo '== member schema'
INSERT INTO member.customer (email, name) VALUES ('buyer@example.com','Test Buyer');
INSERT INTO member.purchase (customer_id, product, boat_query, amount)
  SELECT customer_id,'pedigree_search','Bermuda 40 hull 87', 49.00 FROM member.customer;
INSERT INTO member.payment_ref (customer_id, purchase_id, kind, provider_ref, status, amount, currency)
  SELECT c.customer_id, p.purchase_id, 'checkout_session','cs_test_a1B2c3','complete',49.00,'USD' FROM member.customer c, member.purchase p;
SELECT product, amount, status FROM member.purchase;
\echo '-- card-like digits refused:'
DO $$ BEGIN
  INSERT INTO member.purchase (customer_id, product, boat_query, amount)
    SELECT customer_id,'pedigree_search','4242 4242 4242 4242', 1 FROM member.customer;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: card number refused in free text';
END $$;
DO $$ BEGIN
  INSERT INTO member.payment_ref (customer_id, purchase_id, kind, provider_ref, status)
    SELECT c.customer_id, p.purchase_id, 'payment_intent','4242424242424242','x' FROM member.customer c, member.purchase p;
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: payment_ref accepts Stripe IDs only';
END $$;
