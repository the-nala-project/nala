-- The Nala Project: migration 7 — archives (decision 41).
-- Catalog facts only (what is held where); never plans or images.
-- Adds verdict RED_BOT (site puts a bot wall / challenge in front of us) and 13 archive site verdicts (Maine Maritime already YELLOW_OK from migration 3).
-- Yellow verdicts confirmed by Bernard 2026-11-25.
ALTER TABLE ref.site_policy DROP CONSTRAINT site_policy_verdict_check;
ALTER TABLE ref.site_policy ADD CONSTRAINT site_policy_verdict_check CHECK (verdict IN
  ('YELLOW_OK','REVIEW','RED_ROBOTS','RED_TOS','RED_MANUAL','RED_BOT','GREEN_LICENSED'));

INSERT INTO ref.site_policy VALUES
  ('https://research.mysticseaport.org','Mystic Seaport research site','2026-11-25','allowed (only /wp-admin/ blocked)','no','https://mysticseaport.org/privacy-policy/','Privacy policy only; no anti-automation clause. Catalog facts only, no plans/images (S&S dispute).','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archivesspace.mysticseaport.org','Mystic Seaport ArchivesSpace','2026-11-25','allowed (all rules commented out)','no','https://mysticseaport.org/privacy-policy/','Finding aids (SP-Coll-041 S&S). Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://library.mysticseaport.org','Mystic Seaport library','2026-11-25','allowed (only /wp-admin/ blocked)','no','https://mysticseaport.org/privacy-policy/','Facts only.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archivesspace.mit.edu','MIT Libraries ArchivesSpace','2026-11-25','allowed with crawl-delay 35 and wildcard disallows','no','https://libraries.mit.edu/research-support/notices/copyright-notify/','Copyright notice only. Honor 35 s delay.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://mitmuseum.mit.edu','MIT Museum collections','2026-11-25','not readable (429)','yes (Vercel security checkpoint)',NULL,'Bot wall; manual only.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://www.pem.org','Peabody Essex Museum','2026-11-25','allowed','no','https://www.pem.org/terms-of-use','Bans copying by robot, scraper or crawler; personal non-commercial use only. Manual or WorldCat only.','RED_TOS','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://pem.quartexcollections.com','PEM digital collections','2026-11-25','not readable (403)','yes (403 to bots)',NULL,'Blocked.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://hollisarchives.lib.harvard.edu','Harvard HOLLIS archives','2026-11-25','not readable (202)','yes (AWS WAF challenge)',NULL,'Bot wall; manual only.','RED_BOT','Claude automated check 2026-11-25 (blocked; no override)'),
  ('https://www.maritime.edu','Massachusetts Maritime Academy','2026-11-25','allowed (Drupal system paths blocked)','no','https://www.maritime.edu/terms-of-service','No automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://www.sunymaritime.edu','SUNY Maritime College','2026-11-25','allowed (Drupal system paths blocked)','no',NULL,'No site terms found.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://maritimemuseum.novascotia.ca','Maritime Museum of the Atlantic','2026-11-25','allowed except /search/ and admin','no','https://novascotia.ca/terms/','NS government terms, no automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://archives.novascotia.ca','Nova Scotia Archives','2026-11-25','no robots.txt (allowed)','no','https://novascotia.ca/terms/','NS government terms, no automation clause.','YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)'),
  ('https://mha.mun.ca','Memorial University Maritime History Archive','2026-11-25','not reachable (timeout)','unknown',NULL,'Recheck before any use.','REVIEW','Claude automated check 2026-11-25 (blocked; no override)');
