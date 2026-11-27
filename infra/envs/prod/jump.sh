#!/bin/bash
# Jump host on demand. Usage (from anywhere): infra/envs/prod/jump.sh up | down | status
#   up:   Terraform adds the public IP (shows the change, asks yes), then the VM is started.
#   down: the VM is stopped (deallocated: no compute charge), then Terraform removes the public IP.
# Starting/stopping a VM is not something Terraform tracks, so that part is az vm start / deallocate.
set -euo pipefail
cd "$(dirname "$0")"
VM=vm-jump-nala-prod; RG=rg-nala-prod
TARGETS=(-target=azurerm_public_ip.jump -target=azurerm_network_interface.jump)
case "${1:-status}" in
  up)
    terraform apply -var jumpbox_public_ip=true "${TARGETS[@]}"
    az vm start -g "$RG" -n "$VM" -o none
    echo "Jump host up at $(az network public-ip show -g "$RG" -n pip-jump-nala-prod --query ipAddress -o tsv). It stops itself at 7 pm Eastern." ;;
  down)
    az vm deallocate -g "$RG" -n "$VM" -o none
    # Azure won't delete an attached IP: detach it first, then delete it.
    terraform apply -auto-approve -var jumpbox_public_ip=true -var jumpbox_ip_attached=false "${TARGETS[@]}"
    terraform apply -var jumpbox_public_ip=false "${TARGETS[@]}"
    echo "Jump host down: VM deallocated, public IP removed." ;;
  status)
    az vm get-instance-view -g "$RG" -n "$VM" --query "instanceView.statuses[1].displayStatus" -o tsv
    az network public-ip show -g "$RG" -n pip-jump-nala-prod --query ipAddress -o tsv 2>/dev/null || echo "no public IP" ;;
  *) echo "usage: $0 up|down|status" >&2; exit 2 ;;
esac
