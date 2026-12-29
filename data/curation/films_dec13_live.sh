#!/bin/bash
# Two class films BJ approved Dec 13 2026: LADY MEADOW (Tartan 34C) and BLUE CHANTEY (Hinckley Bermuda 40);
# also the 1980 Crosby-finished Bristol 40 yawl, INTERLUDE (Shannon 50) and the Tartan TOCK 41 class with APRES SKI, all approved the same day.
# BLUE ITACA (Little Harbor 62), approved Dec 14 2026: needs little_harbor_44_live.sh run first.
# Run only as: infra/envs/live/mutate.sh bash data/curation/films_dec13_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
for f in tartan_34c_lady_meadow bermuda_40_blue_chantey shannon_50_interlude tartan_tock bristol_40_crosby little_harbor_62_blue_itaca swan_44_four_winds ss_39_ada swan_56_centerboard swan_60_dream_catcher little_harbor_designer; do
  psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f "data/curation/$f.sql" || die "$f did not load"
done
