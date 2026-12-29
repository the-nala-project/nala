-- Film of the Bristol 40 yawl finished by the Crosby yard, Osterville, on the Bristol 40 class page. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT 'bc9cffe3-1adb-44d9-94c6-155abd858331', 'https://www.youtube.com/watch?v=wLuOsBxJfLc', 'BoatFools Sailing', 'The ULTIMATE Sailboat Barn Find: a 1980 Bristol 40 yawl finished at the Crosby Yacht Yard', 0
 WHERE EXISTS (SELECT 1 FROM core.entity WHERE entity_id = 'bc9cffe3-1adb-44d9-94c6-155abd858331' AND label = 'Bristol 40' AND merged_into IS NULL)
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = 'bc9cffe3-1adb-44d9-94c6-155abd858331' AND url LIKE '%wLuOsBxJfLc%');
