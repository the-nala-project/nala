-- The Nala Project: migration 97 — page views keep which of OUR pages the visitor came from (BJ Dec 28 2026: "do they go
-- beyond the home page?"). Path only, no query string, like `path`. NULL for other sites, typed addresses and bookmarks.
ALTER TABLE member.page_view ADD COLUMN IF NOT EXISTS from_page text CHECK (from_page IS NULL OR length(from_page) <= 300);
COMMENT ON COLUMN member.page_view.from_page IS 'The page of ours the visitor came from (migration 97), path only; NULL when they came from elsewhere.';
