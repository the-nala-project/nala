#!/bin/bash
# Load 10 (BJ "Yes, add them", Dec 13 2026): FRANCES and OPUS TWO on the Morris Frances page, KOLIBRI on the Morris Annie page.
#   infra/envs/live/mutate.sh bash data/curation/morris_photos_live.sh <folder holding pics_frances and pics_annie>
# Safe to repeat: a picture is recognized by its contents. Needs morris_annie_frances.sql on live first.
set -euo pipefail
cd "$(dirname "$0")/../.."
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
D=${1:?folder holding pics_frances and pics_annie}
for f in pics_frances/frances_header.jpg pics_frances/opus_two.jpg pics_annie/kolibri_header.jpg; do
  [ -s "$D/$f" ] || die "missing $D/$f: nothing loaded"
done
LIVE=1 infra/envs/live/add_images.sh "$D/pics_frances" "Morris Frances"
LIVE=1 infra/envs/live/add_images.sh "$D/pics_annie" "Morris Annie"
