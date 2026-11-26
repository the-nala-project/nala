-- The Nala Project: migration 28 — the 35 ft rule applies everywhere, not only to broker listings (BJ Nov 26, 2026:
-- "Sabre 28 sailboats are showing up ... excluded ... under 35 feet").
-- Rule (ADMISSION_STANDARD, admit.rs): LOA 35 ft or more, unless the builder is Morris, Shannon or Hinckley (Morris rule),
-- or the model is on BJ's exception list. Registry lengths can read a little under LOA: 0.5 ft tolerance (34.5 ft).
-- The $200K all-in rule is about one boat's price, so it applies to listings, not to models or registered boats.

CREATE TABLE ref.admission_exception (
    model     citext PRIMARY KEY,
    reason    text NOT NULL,
    added_by  text NOT NULL DEFAULT 'BJ',
    added_on  date NOT NULL DEFAULT current_date
);
INSERT INTO ref.admission_exception (model, reason, added_on) VALUES
  ('Sabre 34', 'BJ Nov 26: marginal, a loss leader; keep despite under 35 ft (and most under the $200K rule)', '2026-11-26');

CREATE FUNCTION ref.size_admitted(p_builder text, p_model text, p_length numeric) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT coalesce(p_length, 0) >= 34.5                                          -- 35 ft, with 0.5 ft registry tolerance
      OR coalesce(p_builder, '') ~* '(morris|shannon|hinckley)'                  -- the Morris rule
      OR EXISTS (SELECT 1 FROM ref.admission_exception e WHERE e.model = p_model) -- BJ's exceptions
$$;
COMMENT ON FUNCTION ref.size_admitted IS '35 ft rule (0.5 ft registry tolerance) + Morris rule + BJ exception list (migration 28)';

-- Apply it to the catalog: groups that fail are skipped (BJ's earlier Sail on them came from a bulk action without the rule)
UPDATE ref.design_cluster
   SET status = 'skip', decided_by = 'rule:size', decided_at = now()
 WHERE status IN ('sail', 'new') AND NOT ref.size_admitted(builder, model_name, median_len);

-- ... and to their images
UPDATE bronze.image SET status = 'rejected', decided_by = 'rule:size', decided_at = now()
 WHERE status <> 'rejected'
   AND design_id IN (SELECT design_id FROM ref.design_cluster WHERE decided_by = 'rule:size' AND design_id IS NOT NULL)
   AND design_id NOT IN (SELECT design_id FROM ref.design_cluster WHERE status = 'sail' AND design_id IS NOT NULL);
