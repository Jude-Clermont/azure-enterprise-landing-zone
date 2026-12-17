#!/usr/bin/env bash
set -euo pipefail
for f in *.sh; do bash -n "$f"; done
keys=$(for env in dev prod; do for region in uksouth ukwest; do for c in network governance firewall hybrid edge workloads; do
  REGION=$region bash lz.sh "$env" lab "$c" key
done; done; done)
[[ $(sort -u <<< "$keys" | wc -l) == 24 ]]
grep -qx 'prod/uksouth/firewall/azure-firewall-routes.tfstate' <<< "$keys"
if bash lz.sh dev lab invalid key; then exit 1; fi
terraform init -backend=false -input=false
terraform validate
terraform test
