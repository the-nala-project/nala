-- The Nala Project: migration 86 — the page migration 85 cited for the Nordhavn 56 MS designer does not name Jeff Leishman; JMYS's other page on the same boat does.
UPDATE bronze.source SET url = 'https://jmys.com/listings/nordhavn-56-nordsail-one-2', title = '2009 Nordhavn 56 (JMYS listing)'
 WHERE url = 'https://jmys.com/listings/nordhavn-56-nordsail-one' AND tag LIKE 'MS85-%';
