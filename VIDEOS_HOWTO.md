# Adding YouTube videos to the site (note for BJ, Dec 11 2026)

The site already has two places for videos:
- `gold.hull_video`: videos about one specific boat, shown on her dossier as "Featured on video" (migration 59)
- `gold.entity_video`: videos about a builder or a class, which play on that builder's or class's page (migration 87)

## Easiest way
Paste the URLs to Claude, one per line, and write the boat, class or builder after each one:

    https://youtu.be/abc...  - Shannon 43
    https://www.youtube.com/watch?v=...  - Bermuda 40 "Anna"

Claude turns the list into the CSV below, fills in the channel and title, and checks each name against the database.

## CSV format: videos about one specific boat (data/curation/hull_videos.csv)

    hull,url,channel,title,published,note
    <hull id or name + sail no>,https://www.youtube.com/watch?v=XXXXXXXXXXX,Yacht Hunters,EP7: Around the world in a B-40,2024-03-01,name on transom at 3:12

## CSV format: videos about a builder or a class (data/curation/entity_videos.csv)

    type,name,url,channel,title,sort
    party,Shannon Yachts,https://www.youtube.com/watch?v=XGVyCP8FV-4,Shannon Boat Company,Meet Walt Schulz,3
    design,Shannon 43,https://www.youtube.com/watch?v=_oF5fhJLC4w,Yacht Hunters,Shannon 43 cutter (EP54),1

`type` is `party` for a builder and `design` for a class.

## Rules for each row
- **Link format:** use the full `https://www.youtube.com/watch?v=` form with the 11-character ID. Remove anything after the ID (`&t=`, `&list=`). Builder and class pages only play links in that exact form; anything else shows up as a plain link. Claude can convert `youtu.be/...` and Shorts links.
- **Matching names:** the name must be what the site already calls that builder, class or boat. For a single boat, the hull ID from her console page is the safest choice.
- **Channel and title** are required. The date and the note are optional. For a single boat, the note says how you know it's her (e.g. the name on the transom).
- **What to leave out:** no owner names, and no contact details copied from a video's description.

## Loading
Loading is a change to the live site. The list goes in as a new migration (like the Shannon videos in migration 87), run
through `infra/envs/live/mutate.sh`, with a full backup afterwards. Nothing goes live without BJ's word.
For just a few boat videos, the console's Videos tab takes them one at a time.
