# Draft: private PostgreSQL behind the web tier (Nov 26, 2026)

Written in the tutor session for BJ. **A draft only: not in infra/, never planned or applied.**
To use it, give it to the dev session ("add infra_draft from code/exercises to infra/envs/dev").
Checked: `terraform validate` passes with the 3 main.tf edits below (azurerm ~> 5.15, Terraform 1.17.2).

## The security model
| Layer | Who can get in | How |
|---|---|---|
| Web tier (Container Apps in snet-apps) | Everyone on the internet | HTTPS only (Azure certificate); NSG allows 80/443 only |
| PostgreSQL | **Only** snet-apps and snet-admin, on 5432 | Private endpoint in snet-pe + private DNS; NSG denies everything else; **public access OFF** |
| Jump host (snet-admin, optional) | Only your home IP, on 22 | SSH keys only, no password; shuts down at 7 pm every day |
| Logins | Still Entra tokens (no DB passwords) | The web app gets its own managed identity |

## The 3 edits needed in infra/envs/dev/main.tf
1. PostgreSQL server: `public_network_access_enabled = false`, and **delete** the `azurerm_postgresql_flexible_server_firewall_rule "admin"` block.
2. Subnet `snet-pe`: add `private_endpoint_network_policies = "Enabled"` (otherwise the NSG rules are ignored).
3. Subnet `snet-apps`: add a `delegation` block for `Microsoft.App/environments` (action `Microsoft.Network/virtualNetworks/subnets/join/action`).

## Safe rollout order (so you never lock yourself out)
1. Apply the draft **without** edit 1: private endpoint, DNS, NSGs, Container Apps, jump host (`jumpbox_enabled = true`).
2. Test the tunnel: `ssh -N -L 5432:<server fqdn>:5432 nala@<jump ip>`, then connect to `localhost` with your Entra token.
3. Update `db/apply_dev.sh` to use the tunnel (host = localhost, keep sslmode=require).
4. Only then apply edit 1 (public access off). The PostgreSQL server is not rebuilt.

## Rough monthly cost (check the Azure calculator first)
| Item | About |
|---|---|
| Private endpoint | ~$7 |
| Private DNS zone | ~$0.50 |
| Container Apps (Consumption, scale to zero) | ~$0 at demo traffic |
| Jump host B1ls + public IP (only while it exists) | ~$4-8 |
| NSGs, VNet, subnets | $0 |

## Not included (on purpose)
- A real WAF (Front Door or Application Gateway WAF) costs much more; add it when the site is public with members.
- Private endpoints for Storage and Key Vault: the collector uploads from your Mac, so make them private once it runs in Azure.
- Custom domain (yachtpedigree.com) on the web app: add once the domain is bought.
