-- The Nala Project: migration 86 — the page migration 85 cited for the Nordhavn 56 MS designer does not name Jeff Leishman; JMYS's
-- other page on the same boat does. Sources are append-only: retire the link and write it again with the right source.
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
VALUES ('MS86-1', 'broker', 'https://jmys.com/listings/nordhavn-56-nordsail-one-2', '2009 Nordhavn 56 (JMYS listing)', 'JMYS', 'YELLOW_OK', now());

CREATE TEMP TABLE old ON COMMIT DROP AS
SELECT r.* FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Nordhavn 56 MS'
 WHERE r.rel_type = 'designed' AND r.asserted_by = 'migration:85' AND r.recorded_to IS NULL;
UPDATE core.relationship SET recorded_to = now() WHERE rel_id IN (SELECT rel_id FROM old);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, source_id)
SELECT from_entity, to_entity, 'designed', '(,)', 'migration:86', 'curator', 'single_source', 'accepted', 'migration:86', now(),
       (SELECT source_id FROM bronze.source WHERE tag = 'MS86-1') FROM old;
