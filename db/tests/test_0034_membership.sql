-- Test migration 34 (rolled back): a 3-pack buyer unlocks two boats; the same boat twice costs nothing; card digits refused
\i migrations/20261127000034_membership.sql
\pset footer off
INSERT INTO member.customer (customer_id, email, has_account, email_verified) VALUES ('00000000-0000-0000-0000-0000000000a1', 'test@example.com', true, true);
INSERT INTO member.purchase (customer_id, product, amount, status) VALUES ('00000000-0000-0000-0000-0000000000a1', 'dossier_3', 0, 'paid');
INSERT INTO member.entitlement (customer_id, kind, credits, purchase_id)
  SELECT '00000000-0000-0000-0000-0000000000a1', 'dossier_credit', 3, purchase_id FROM member.purchase ORDER BY purchase_id DESC LIMIT 1;
SELECT gold.dossier_completeness('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_pct,
       gold.dossier_completeness((SELECT h.entity_id FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
         ORDER BY gold.dossier_completeness(h.entity_id) LIMIT 1)) AS sparsest_pct;
SELECT member.unlock_dossier('00000000-0000-0000-0000-0000000000a1',
         (SELECT h.entity_id FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
          ORDER BY gold.dossier_completeness(h.entity_id) LIMIT 1)) AS sparse_boat,
       (SELECT credits FROM member.entitlement WHERE kind = 'dossier_credit') AS credits_still;
SELECT member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a') AS unlock_scooch,
       member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a') AS again_free,
       member.unlock_dossier('00000000-0000-0000-0000-0000000000a1', '51bbe820-6e43-4f14-8c06-fda2ecb9756d') AS unlock_second;
SELECT kind, credits, hull_id IS NOT NULL AS has_boat FROM member.entitlement ORDER BY entitlement_id;
SELECT product, kind, dossier_credits, owner_access FROM member.product ORDER BY product;
DO $$ BEGIN
  INSERT INTO member.customer (email, display_name) VALUES ('x@example.com', 'card 4111 1111 1111 1111');
  RAISE EXCEPTION 'card digits were NOT refused';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK: card digits refused';
END $$;
-- give-to-get: 1 shared verified report opens all-class figures; 3 earn a free credit; private or unverified reports count for nothing
INSERT INTO member.owned_boat (customer_id, hull_id, verification) VALUES ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'document_checked');
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'private', true),
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'anonymous_benchmarks', false);
SELECT 'after private + unverified' AS step, count(*) FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'job_report', 'anonymous_benchmarks', true);
SELECT 'after 1 shared verified' AS step, string_agg(kind, ', ') FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
UPDATE member.contribution SET verified = true WHERE verified = false;
INSERT INTO member.contribution (customer_id, hull_id, kind, sharing, verified) VALUES
  ('00000000-0000-0000-0000-0000000000a1', '418e436f-5747-47d5-88d6-a085763ff58a', 'maintenance', 'show_on_dossier', true);
SELECT 'after 3 shared verified' AS step, string_agg(kind || coalesce(' ' || credits, ''), ', ') FILTER (WHERE source = 'reward') AS rewards FROM member.entitlement;
SELECT member.owner_verified_history('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_badge,
       member.owner_verified_history('51bbe820-6e43-4f14-8c06-fda2ecb9756d') AS other_badge;
