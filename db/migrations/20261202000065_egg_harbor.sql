-- The Nala Project: migration 65 — Egg Harbor Yachts joins the power builders (BJ Dec 2 2026: "we need to add egg harbor").
-- Egg Harbor, New Jersey: sportfishermen and convertibles from 1946 (wood, then fiberglass), a classic East Coast power yard.
-- Builder + confirmed spellings + power-only builder (its registered boats never match a sail design). The catalog recount and
-- the registry fleet run then bring its size groups and hulls in (infra/envs/live/egg_harbor.sh).

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Egg Harbor Yachts', 'migration:65'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Egg Harbor Yachts' AND merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a, ARRAY['Egg Harbor Yachts'], 'confirmed', 'power builder (BJ Dec 2 2026; migration 65)', current_date, 'BJ', current_date
  FROM unnest(ARRAY['Egg Harbor Yachts', 'Egg Harbor Yacht', 'Egg Harbor', 'Egg Harbor Boat Co', 'Egg Harbor Boat Company',
                    'Egg Harbor Yacht Co', 'Egg Harbor Yacht Company', 'Egg Harbor Yachts Inc', 'Egg Harbor Yacht Corp']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a);

INSERT INTO ref.power_builder (spelling, note) VALUES ('Egg Harbor', 'sportfishermen and convertibles (BJ Dec 2 2026)')
ON CONFLICT (spelling) DO NOTHING;

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at)
SELECT p.entity_id, a.attr, to_jsonb(a.val), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 2 2026: add Egg Harbor to the power builders', now()
  FROM core.entity p CROSS JOIN (VALUES ('party_role', 'builder'), ('location', 'Egg Harbor City, New Jersey')) a(attr, val)
 WHERE p.entity_type = 'party' AND p.label = 'Egg Harbor Yachts' AND p.merged_into IS NULL
   AND EXISTS (SELECT 1 FROM core.attribute_def d WHERE d.attribute = a.attr)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);
