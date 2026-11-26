-- The Nala Project: migration 29 — BJ Nov 26, 2026: "add valiant exceptions".
-- The Valiant 32 (Perry) is under 35 ft and Valiant is not a Morris-rule builder: kept on the exception list.
INSERT INTO ref.admission_exception (model, reason, added_on) VALUES
  ('Valiant 32', 'BJ Nov 26: Perry Valiant, keep despite under 35 ft', '2026-11-26')
ON CONFLICT (model) DO NOTHING;

-- the rule had skipped its catalog group: back to undecided so BJ can mark it Sail
UPDATE ref.design_cluster SET status = 'new', decided_by = NULL, decided_at = NULL
 WHERE builder = 'Valiant Yachts' AND length_ft = 32 AND decided_by = 'rule:size';
