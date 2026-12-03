#!/bin/bash
# Switch yachtpedigree.com to LIVE (real) payments. BJ runs this himself, once, after activating the Stripe account.
#   infra/envs/live/stripe_go_live.sh
# 1. asks for the LIVE secret key (hidden typing; never printed, never in git)
# 2. creates in Stripe LIVE mode: product "Hull Dossier, 1 boat" with a $29 one-time price, and the webhook
#    https://yachtpedigree.com/stripe/webhook (checkout.session.completed)
# 3. saves the key, the webhook secret and the price id in .env.live (private, git-ignored, backed up by up.sh)
# 4. runs up.sh, which gives them to the app with NALA_STRIPE_LIVE=1 and puts the live price on the dossier product
# Back to test mode: delete the three STRIPE_LIVE_* lines from .env.live and run up.sh.
set -euo pipefail
. "$(dirname "$0")/lib.sh"; mutate_guard "$@"   # SOP: backup before and after
cd "$(dirname "$0")/../../.."
ENVF=.env.live
[ -f "$ENVF" ] || { echo "STOP: $ENVF not found"; exit 1; }
grep -q '^STRIPE_LIVE_SECRET_KEY=' "$ENVF" && { echo "STOP: live Stripe values are already in $ENVF (nothing done)"; exit 1; }
read -rs -p "Stripe LIVE secret key (sk_live_... or rk_live_..., typing is hidden): " K; echo
K=$(printf '%s' "$K" | tr -d '[:space:]')
echo "received: ${K:0:8}... (${#K} characters)"   # the first 8 characters say which kind of key it is; the rest stays hidden
case "$K" in
  sk_live_*|rk_live_*) [ ${#K} -ge 60 ] || { echo "STOP: too short for a full key: copy the whole key, not the shortened one Stripe displays"; exit 1; } ;;
  "")        echo "STOP: nothing was pasted (the clipboard was empty)"; exit 1 ;;
  pk_*)      echo "STOP: that is the PUBLISHABLE key (pk_): use the SECRET key (sk_live_)"; exit 1 ;;
  sk_test_*|rk_test_*) echo "STOP: that is a TEST key: switch Stripe out of test mode / the sandbox first"; exit 1 ;;
  *)         echo "STOP: that is not a Stripe secret key"; exit 1 ;;
esac
api() { local path=$1; shift   # the key goes to curl on stdin, not on the command line
  printf 'user = "%s:"\n' "$K" | curl -s -K - "https://api.stripe.com/v1/$path" "$@"; }
field() { python3 -c 'import json,sys
d=json.load(sys.stdin)
if "error" in d: sys.exit("Stripe error: "+d["error"].get("message","?"))
print(d[sys.argv[1]])' "$1"; }
PROD=$(api products -d "name=Hull Dossier, 1 boat" -d "description=The full, sourced pedigree record of one yacht" | field id)
PRICE=$(api prices -d "product=$PROD" -d unit_amount=2900 -d currency=usd | field id)
WH=$(api webhook_endpoints -d "url=https://yachtpedigree.com/stripe/webhook" -d "enabled_events[]=checkout.session.completed" | field secret)
( umask 077; { echo "# Stripe LIVE (stripe_go_live.sh, $(date))"
               echo "STRIPE_LIVE_SECRET_KEY=$K"; echo "STRIPE_LIVE_WEBHOOK_SECRET=$WH"; echo "STRIPE_LIVE_PRICE_DOSSIER_1=$PRICE"; } >> "$ENVF" )
unset K WH
echo "Stripe live: product $PROD, price $PRICE (\$29), webhook created; saved in $ENVF. Now running up.sh ..."
infra/envs/live/up.sh
