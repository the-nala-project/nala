#!/bin/bash
# The revived old-prod database, kept stopped for app testing (BJ, Dec 1 2026).
# Usage: infra/envs/live/testdb.sh start|stop|status
# Azure restarts a stopped server after 7 days; run "stop" again if status says Ready and you're not testing.
set -e
G=rg-nala-prod; N=psql-nala-prod-revived
case "$1" in
  start)  az postgres flexible-server start -g $G -n $N -o none; echo "$N started" ;;
  stop)   az postgres flexible-server stop  -g $G -n $N -o none; echo "$N stopped" ;;
  status|"") az postgres flexible-server show -g $G -n $N --query state -o tsv ;;
  *) echo "usage: $0 start|stop|status"; exit 1 ;;
esac
