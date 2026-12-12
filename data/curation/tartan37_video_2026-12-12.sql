-- Tartan 37 class video 92HUthN4HMo "Tartan 37 Walkthrough" (Arne with the boats, 2022, Oak Harbor Marina).
-- BJ Dec 12 2026: "it is an S&S, it has a centerboard" (the S&S Tartan 37, not the 3700). Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT d.entity_id, 'https://www.youtube.com/watch?v=92HUthN4HMo', 'Arne with the boats', 'Tartan 37 Walkthrough', 2
  FROM core.entity d WHERE d.entity_type = 'design' AND d.label = 'Tartan 37' AND d.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
SELECT 'Tartan 37: ' || count(*) || ' class videos' FROM gold.entity_video ev JOIN core.entity d ON d.entity_id = ev.entity_id
 WHERE d.label = 'Tartan 37' AND d.entity_type = 'design' AND d.merged_into IS NULL;
COMMIT;
