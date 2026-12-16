-- Plain titles for three films whose own titles sell the bargain; the films stay (BJ, Dec 15 2026: "runs counter to my 200k all in assertion", "not our crowd").
-- Old titles are printed first. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE t ON COMMIT DROP AS SELECT * FROM (VALUES
  ('%pzd4ibBOUS0%', 'A vintage Hinckley Pilot 35, a look through her'),
  ('%qbUaJLtHo4E%', 'A one-owner Tartan 37, the full tour'),
  ('%K5PNJ-UovBg%', 'A Bristol 40, a look through her')) v(url, title);
SELECT v.url, v.title AS old_title, t.title AS new_title FROM gold.entity_video v JOIN t ON v.url LIKE t.url;
SELECT v.url, v.title AS old_title, t.title AS new_title FROM gold.hull_video v JOIN t ON v.url LIKE t.url;
UPDATE gold.entity_video v SET title = t.title FROM t WHERE v.url LIKE t.url AND v.title <> t.title;
UPDATE gold.hull_video v SET title = t.title FROM t WHERE v.url LIKE t.url AND v.title <> t.title;
COMMIT;
