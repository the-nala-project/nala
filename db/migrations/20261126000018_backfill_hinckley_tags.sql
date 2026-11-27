-- The Nala Project: migration 18 — give the 36 Hinckley sources loaded before tags existed their cite tag (BJ Nov 26, 2026: "Yes, write it").
-- Tag = 'HYB-' + the YachtBroker ID at the end of the URL, e.g. .../gozzard-37a-1999-10162503/ -> HYB-10162503 (same as the loader).
-- bronze.source is append-only (decision 25). This ONE backfill switches the guard off, fills ONLY empty tags,
-- logs each change in core.change_log, and switches the guard back on, all in the same transaction.

ALTER TABLE bronze.source DISABLE TRIGGER source_no_update;

WITH t AS (
  UPDATE bronze.source
     SET tag = 'HYB-' || substring(url FROM '-([0-9]+)/?$')
   WHERE tag IS NULL
     AND url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%'
     AND substring(url FROM '-([0-9]+)/?$') IS NOT NULL
  RETURNING source_id, tag
)
INSERT INTO core.change_log (event_type, source_id, actor, payload)
SELECT 'source_tag_backfilled', source_id, current_user,
       jsonb_build_object('tag', tag, 'migration', 18, 'reason', 'tag column was empty when first loaded')
  FROM t;

ALTER TABLE bronze.source ENABLE TRIGGER source_no_update;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM bronze.source WHERE tag IS NULL AND url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%') THEN
    RAISE EXCEPTION 'some Hinckley sources still have no tag';
  END IF;
  -- the 36 is dev's Hinckley load; on an empty database (a production rebuild, decision 71) there is nothing to backfill
  IF EXISTS (SELECT 1 FROM bronze.source WHERE url LIKE 'https://hinckleybrokerage.com/yachts-for-sale/%')
     AND (SELECT count(*) FROM core.change_log WHERE event_type = 'source_tag_backfilled') <> 36 THEN
    RAISE EXCEPTION 'expected 36 tags backfilled';
  END IF;
END $$;
