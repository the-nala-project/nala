#!/bin/bash
# One-time: connect yachtpedigree.com to Stripe TEST mode. BJ runs this himself; no key is ever printed.
# 1. takes the test secret key from .env.stripe (the same sandbox dev uses)
# 2. creates the Stripe webhook https://yachtpedigree.com/stripe/webhook (checkout.session.completed)
# 3. stores both secrets in the prod Key Vault
set -euo pipefail
cd "$(dirname "$0")/../../.."
KV=$(cd infra/envs/prod && terraform output -raw key_vault)
K=$(grep '^STRIPE_SECRET_KEY=' .env.stripe | cut -d= -f2- | tr -d "\"' ")
case "$K" in sk_test_*|rk_test_*) ;; *) echo "STOP: the key in .env.stripe is not a TEST key"; exit 1;; esac
W=$(stripe webhook_endpoints create --api-key "$K" --url https://yachtpedigree.com/stripe/webhook \
      -d "enabled_events[]=checkout.session.completed" | python3 -c 'import json,sys; print(json.load(sys.stdin)["secret"])')
az keyvault secret set --vault-name $KV --name stripe-secret-key --value "$K" -o none
az keyvault secret set --vault-name $KV --name stripe-webhook-secret --value "$W" -o none
unset K W
echo "Done: both Stripe test secrets are in $KV. Tell the prod session to switch them on."
