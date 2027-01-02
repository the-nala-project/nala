-- BJ Jan 2 2027: "move to 10 sections". Races and regattas and Ownership turnover were fixed at false for every boat (we don't
-- collect them), so no dossier could pass 83%. The % now counts the 10 sections we collect; the report's "Not on file yet" still
-- lists the two as research gaps. gold.dossier_completeness reads this function, so the buying floor (min_dossier_pct) follows.
-- Changes no stored data.
CREATE OR REPLACE FUNCTION gold.dossier_sections(p_hull uuid) RETURNS TABLE (section text, filled boolean) LANGUAGE sql STABLE AS $$
  WITH c AS (SELECT attribute FROM core.claim WHERE entity_id = p_hull AND recorded_to IS NULL AND status IN ('accepted','proposed','disputed')),
       d AS (SELECT to_entity AS id FROM core.relationship WHERE from_entity = p_hull AND rel_type = 'instance_of_design'
               AND recorded_to IS NULL AND status <> 'rejected'),
       who AS (SELECT r.from_entity AS id FROM core.relationship r JOIN d ON r.to_entity = d.id
               WHERE r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status <> 'rejected')
  SELECT * FROM (VALUES
    ('Images', EXISTS (SELECT 1 FROM bronze.image i WHERE i.status = 'accepted'
                        AND (i.design_id IN (SELECT id FROM d) OR i.party_id IN (SELECT id FROM who)))),
    ('Lineage', EXISTS (SELECT 1 FROM who) OR EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = p_hull
                        AND rel_type = 'hull_built_by' AND recorded_to IS NULL AND status <> 'rejected')),
    ('Specifications', (SELECT count(DISTINCT attribute) FROM c WHERE attribute IN ('year_built','loa_ft','lwl_ft','beam_ft',
                        'draft_max_ft','displacement_lb','ballast_lb','sail_area_sqft','hull_material')) >= 5),
    ('Survival status', coalesce((SELECT survival <> 'Unknown' FROM gold.hull_survival WHERE hull_id = p_hull), false)),
    ('Registry record', EXISTS (SELECT 1 FROM c WHERE attribute IN ('uscg_status','registration','hailing_port'))),
    ('Sister ships', (SELECT count(*) FROM core.relationship r JOIN d ON r.to_entity = d.id WHERE r.rel_type = 'instance_of_design'
                        AND r.recorded_to IS NULL AND r.status <> 'rejected') > 1),
    ('Price history', EXISTS (SELECT 1 FROM gold.price_point WHERE hull_id = p_hull)),
    ('Equipment', EXISTS (SELECT 1 FROM c WHERE attribute = 'gear')),
    ('Hull number / HIN', EXISTS (SELECT 1 FROM c WHERE attribute IN ('hull_no','hin'))),
    ('Refit and yard history', EXISTS (SELECT 1 FROM gold.hull_systems(p_hull) WHERE kind <> 'original'))
  ) AS t(section, filled)
$$;
