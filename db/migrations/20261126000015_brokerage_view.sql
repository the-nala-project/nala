-- The Nala Project: migration 15 — gold.brokerage (BJ Nov 26, 2026: "do we need a brokerage view?" -> yes)
-- A brokerage is a party with role 'brokerage' or that listings point to with `listed_by`.
-- Counts use ACCEPTED facts only (gold = what the curator has decided).
CREATE VIEW gold.brokerage AS
WITH l AS (   -- each accepted listing of each brokerage
  SELECT r.to_entity AS broker_id, r.from_entity AS listing_id
    FROM gold.relationship_current r
   WHERE r.rel_type = 'listed_by'
)
SELECT p.entity_id, p.name, p.location, p.website,
       (SELECT count(*) FROM l WHERE l.broker_id = p.entity_id) AS listings,
       (SELECT count(*) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'listing_status' AND c.value_text = 'active') AS active,
       (SELECT count(*) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'listing_status' AND c.value_text = 'sold') AS sold,
       (SELECT min((c.value ->> 'amount')::numeric) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'ask_price') AS lowest_ask,
       (SELECT max((c.value ->> 'amount')::numeric) FROM l JOIN gold.claim_current c ON c.entity_id = l.listing_id
         WHERE l.broker_id = p.entity_id AND c.attribute = 'ask_price') AS highest_ask,
       (SELECT count(DISTINCT d.to_entity) FROM l
          JOIN gold.relationship_current h ON h.from_entity = l.listing_id AND h.rel_type = 'listing_of'
          JOIN gold.relationship_current d ON d.from_entity = h.to_entity AND d.rel_type = 'instance_of_design'
         WHERE l.broker_id = p.entity_id) AS designs_carried
  FROM gold.party p
 WHERE gold.has_role(p.entity_id, 'brokerage')
    OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'listed_by'
                AND r.recorded_to IS NULL AND r.status <> 'rejected');
