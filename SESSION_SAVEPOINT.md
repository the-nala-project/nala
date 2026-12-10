# Session savepoint (Dec 10, 2026)

**Where we are**
- Branch `claude/great-dijkstra-7yxmxj` matches GitHub; last work commit c32d4b7 (Stripe test setup script).
- Prod is live at yachtpedigree.com; prod loads done (runbook through 11b).
- A previous session crashed while BJ was doing an Azure devicelogin. The task that login was for is unknown;
  best guess: switching on Stripe test mode in prod after `infra/envs/prod/stripe_test_setup.sh`.

**Environment**
- Cloud environment "nala" (personal) now exists: allows management.azure.com, graph.microsoft.com,
  kv-nala-prod-csn8 and kv-nala-dev-csn8 vaults. Use it for any Azure work (the Default environment blocks Azure).
- Azure CLI installs automatically in nala sessions (environment setup script). Then run
  `az login --use-device-code` (BJ enters the code at login.microsoft.com/device).
- Prod Key Vault firewall opened to all IPs (BJ, Dec 10); Azure security defaults disabled by BJ so cloud logins work.

**Resume prompt**
> Read SESSION_SAVEPOINT.md. Run `az login --use-device-code`, give me the code,
> then ask me which task we were on (probably the Stripe test switch-on in prod).

**Open questions for BJ**
- `stripe_test_setup.sh` HAS been run: stripe-secret-key and stripe-webhook-secret are in kv-nala-prod-csn8 (checked Dec 10).
- What was the Azure login for?
