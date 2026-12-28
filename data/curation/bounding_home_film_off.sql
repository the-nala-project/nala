-- BOUNDING HOME (USCG 971201, 1991 Hinckley): the "Alden Caravelle 42" walkthrough film comes off her page (BJ Dec 28 2026:
-- "you have a video on an alden and next to it you are calling it a hinckley sw 42"). Hidden, not deleted: status 'proposed'.
BEGIN;
UPDATE gold.hull_video SET status = 'proposed',
       note = coalesce(note, '') || ' | taken off Dec 28 2026 (BJ): the film is titled Alden Caravelle 42, she is a Hinckley Sou''wester 42'
 WHERE hull_id = '34411d7f-121b-4c12-8266-8e7deb98d654' AND url = 'https://www.youtube.com/watch?v=nq7gkfpbAjw' AND status = 'accepted';
SELECT CASE WHEN EXISTS (SELECT 1 FROM gold.hull_video WHERE hull_id = '34411d7f-121b-4c12-8266-8e7deb98d654' AND url LIKE '%nq7gkfpbAjw' AND status = 'accepted')
            THEN 'STILL ON HER PAGE' ELSE 'Alden film is off BOUNDING HOME' END AS result;
COMMIT;
