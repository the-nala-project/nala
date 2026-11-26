-- Test migration 26 (rolled back)
\i migrations/20261126000026_images.sql
INSERT INTO bronze.image (sha256, depicts, kind, subject, source, local_path, license) VALUES ('x','sistership','brochure','Hinckley Bermuda 40','Wikimedia Commons','bronze_local/images/x.jpg','Public domain');
SELECT subject, depicts, kind, license, status FROM bronze.image;
SAVEPOINT s;
DO $$ BEGIN INSERT INTO bronze.image (sha256, depicts, kind, subject, source, local_path, license) VALUES ('y','sistership','photo','X','broker','p','All rights reserved'); RAISE NOTICE 'BAD: accepted'; EXCEPTION WHEN check_violation THEN RAISE NOTICE 'good: an all-rights-reserved image is refused'; END $$;
