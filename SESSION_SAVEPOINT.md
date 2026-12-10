# Session savepoint (Dec 10, 2026)

**Where we are**
- Branch `claude/great-dijkstra-7yxmxj` matches GitHub; last work commit c32d4b7 (Stripe test setup script).
- Prod is live at yachtpedigree.com; prod loads done (runbook through 11b).
- A previous session crashed while BJ was doing an Azure devicelogin. The task that login was for is unknown;
  best guess: switching on Stripe test mode in prod after `infra/envs/prod/stripe_test_setup.sh`.

**Environment**
- Cloud environment "nala" (personal) now exists: allows management.azure.com, graph.microsoft.com,
  kv-nala-prod-csn8 and kv-nala-dev-csn8 vaults. Use it for any Azure work (the Default environment blocks Azure).
- Azure CLI is not preinstalled: `pip install -q --ignore-installed argcomplete azure-cli`, then
  `az login --use-device-code` (BJ enters the code at login.microsoft.com/device).
- Not signed in to Azure. The login was stopped at BJ's request.

**Resume prompt**
> Read SESSION_SAVEPOINT.md. Install Azure CLI, run `az login --use-device-code`, give me the code,
> then ask me which task we were on (probably the Stripe test switch-on in prod).

**Open questions for BJ**
- Has `stripe_test_setup.sh` been run (are both Stripe secrets in kv-nala-prod-csn8)?
- What was the Azure login for?
