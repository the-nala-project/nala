-- The Nala Project: migration 64 — Derecktor Shipyards joins the builders (BJ Dec 2 2026: "a builder I missed").
-- Founded 1947 by Robert E. Derecktor in Mamaroneck, New York; yards today in New York, Maine and Fort Pierce, Florida
-- (1,500-ton hoist). Mostly custom one-offs (wooden ocean racers, 12-Metres Valiant 1970 and Mariner 1974, Stars & Stripes
-- 1986, the maxi Ondine 1974), so it gets a Builders entry and its history, not classes. Sources: derecktor.com/history/,
-- en.wikipedia.org/wiki/Derecktor_Shipyards, derecktor.com/derecktor-built-vessels/.

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Derecktor Shipyards', 'migration:64'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Derecktor Shipyards' AND merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a, ARRAY['Derecktor Shipyards'], 'confirmed', 'BJ Dec 2 2026 (migration 64)', current_date, 'BJ', current_date
  FROM unnest(ARRAY['Derecktor Shipyards', 'Derecktor', 'Derecktor Inc', 'Robert E. Derecktor', 'Robert E Derecktor', 'Derecktor Shipyard']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a);

INSERT INTO core.claim (entity_id, attribute, value, locator, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT p.entity_id, a.attr, to_jsonb(a.val), a.src, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 2 2026: a builder we missed', now(), NULL
  FROM core.entity p
 CROSS JOIN (VALUES
   ('party_role',        'builder',                                             'https://derecktor.com/history/'),
   ('party_status',      'active',                                              'https://derecktor.com/history/'),
   ('location',          'Mamaroneck, New York (founded 1947); yards in New York, Maine and Fort Pierce, Florida', 'https://derecktor.com/history/'),
   ('website',           'https://derecktor.com/',                              'https://derecktor.com/'),
   ('service_specialty', 'refits and restorations of classic and large sailing yachts; 12-Metre restoration; 1,500-ton hoist at Fort Pierce', 'https://derecktor.com/history/')
 ) a(attr, val, src)
 WHERE p.entity_type = 'party' AND p.label = 'Derecktor Shipyards' AND p.merged_into IS NULL
   AND EXISTS (SELECT 1 FROM core.attribute_def d WHERE d.attribute = a.attr)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);
