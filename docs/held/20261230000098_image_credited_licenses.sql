-- The Nala Project: migration 98. Pictures posted publicly (Facebook, race and press photos) go up credited to the poster or photographer
-- (BJ, Dec 2026: "credit them and use them"; he takes one down if asked). The check only allowed public domain, CC, own work and
-- used with permission, so LOVE & WAR's Sydney Hobart photo on the S&S 47 class page was refused (Dec 30 2026). Loosens a check: no data changes.
ALTER TABLE bronze.image DROP CONSTRAINT IF EXISTS image_license_check;
ALTER TABLE bronze.image ADD CONSTRAINT image_license_check
  CHECK (license ~* '^(public domain|pd|cc0|cc[- ]by|own work|used with permission|by permission|shared on facebook|shared by|credited)');
