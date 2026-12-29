-- The Tartan 34 and 37 brochure covers also show on Tartan Marine's card on /builders (BJ Dec 13 2026). Run after add_images.sh; safe to repeat.
UPDATE bronze.image i SET party_id = p.entity_id, kind = 'brochure'
  FROM core.entity p
 WHERE p.entity_type = 'party' AND p.label = 'Tartan Marine' AND p.merged_into IS NULL AND i.status = 'accepted'
   AND i.title IN ('tartan_34_brochure_cover_header.jpg', 'tartan_37_brochure_front_header.jpg');
SELECT count(*) AS covers_on_builder_page FROM bronze.image i JOIN core.entity p ON p.entity_id = i.party_id WHERE p.label = 'Tartan Marine';  -- 2
