-- The Nala Project: migration 6 — Hinckley brokerage moved to its own domain (decision 39).
-- New site = new policy check (decision 35). Verdict confirmed by Bernard 2026-11-25.
INSERT INTO ref.site_policy VALUES
  ('https://hinckleybrokerage.com','Hinckley Yacht Brokerage (brokerage site)','2026-11-25',
   'allowed (only /wp-admin/ blocked)','no (Cloudflare video only)','https://hinckleybrokerage.com/privacy-legal/',
   'No anti-automation clause. YachtBroker (IYBA) platform: licensed feed is the green path. Facts only.',
   'YELLOW_OK','Confirmed by Bernard 2026-11-25 (Claude read terms)');
