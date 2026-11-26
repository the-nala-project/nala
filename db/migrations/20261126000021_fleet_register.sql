-- The Nala Project: migration 21 — fleet register (decision 55, BJ Nov 26, 2026: "Load clear ones only").
-- Every USCG-documented boat that clearly fits one of our designs becomes a hull, listed for sale or not.
-- uscg_status records, month by month, whether the boat is still in the Coast Guard file (survival / scarcity counts).

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('uscg_status', '{hull}', 'text', NULL, false,
   'documented | not_in_uscg_file. Valid from the USCG snapshot month it was seen (fleet register, decision 55)')
ON CONFLICT (attribute) DO NOTHING;
