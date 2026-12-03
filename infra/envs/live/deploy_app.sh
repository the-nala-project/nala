#!/bin/bash
# Deploy a new app version: ONLY swaps the container image. Never touches the database or anything else.
#   infra/envs/live/deploy_app.sh <git sha>      (an image the GitHub "images" workflow has built)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # SOP: backup before and after
[ $# -eq 1 ] || die "usage: deploy_app.sh <git sha or full image>"
IMG="$1"; [[ "$IMG" == *:* ]] || IMG="ghcr.io/the-nala-project/nala-web:$IMG"
say "deploying $IMG"
az containerapp update -n "$(out web_app)" -g "$(out resource_group)" --image "$IMG" -o none
sed -i '' "s|^web_image .*|web_image             = \"$IMG\"|" "$HERE/terraform.tfvars" 2>/dev/null || true
URL=$(out web_url)
for i in $(seq 1 20); do c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$URL/healthz" || true); [ "$c" = 200 ] && break; sleep 15; done
echo "healthz: $c   home: $(curl -s -o /dev/null -w '%{http_code}' --max-time 30 "$URL/")   ($URL)"
