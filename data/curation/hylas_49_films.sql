-- Hylas 49 films BJ sent Dec 13 2026. Adds only; safe to run twice. NOT live until BJ says yes.
-- 1999 and before = Hylas 49; 2000 on = the modern twin. Windhorse: the link sent was Cirsium's; this is Windhorse's own film.
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label IN ('Hylas 49', 'Hylas 49 (2000 on)') AND merged_into IS NULL) <> 2
  THEN RAISE EXCEPTION 'expected Hylas 49 and Hylas 49 (2000 on), one each'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.ti, v.n
  FROM (VALUES
    ('Hylas 49',           'mkdV9xnZfAc', 'David Walters Yachts',    'Mara, a 1998 Hylas 49', 2),
    ('Hylas 49',           'nNqFhFSS8c0', 'Arne with the boats',     'A Hylas 49 in Annapolis: a quick walk through', 3),
    ('Hylas 49 (2000 on)', 'JqfSikb2saw', 'David Walters Yachts',    'Windhorse, a 2003 Hylas 49', 2),
    ('Hylas 49 (2000 on)', 'k22lwz1yPOc', 'North Point Yacht Sales', 'Finally, a 2007 Hylas 49', 3)) v(cls, id, ch, ti, n)
  JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.cls AND e.merged_into IS NULL
ON CONFLICT DO NOTHING;
COMMIT;
