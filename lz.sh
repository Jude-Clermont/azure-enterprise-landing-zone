#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
envname=${1:?environment}
profile=${2:?profile}
component=${3:?deployment}
action=${4:-plan}
region=${REGION:-uksouth}
[[ $envname =~ ^[a-z][a-z0-9]{1,7}$ && $region =~ ^(uksouth|ukwest)$ && $profile =~ ^(lab|standard|enterprise)$ ]] || exit 2
case "$component" in
 network) kind=vnet-peering-dns ;;
 firewall) kind=azure-firewall-routes ;;
 governance) kind=azure-policy-rbac ;;
 hybrid) kind=vpn-expressroute-resolver ;;
 edge) kind=waf-frontdoor ;;
 workloads) kind=private-storage-vm ;;
 *) exit 2 ;;
esac
key="$envname/$region/$component/$kind.tfstate"
echo "$key"
if [[ $action == key ]]; then exit 0; fi
: "${ARM_SUBSCRIPTION_ID:?}" "${STATE_ACCOUNT:?}" "${STATE_CONTAINER:?}"
export TF_DATA_DIR="$PWD/.terraform/$envname/$region/$component"
export TF_VAR_environment="$envname" TF_VAR_profile="$profile" TF_VAR_region="$region" TF_VAR_deployment="$component"
export TF_WORKSPACE=default
terraform init -input=false -reconfigure -backend-config="storage_account_name=$STATE_ACCOUNT" -backend-config="container_name=$STATE_CONTAINER" -backend-config="key=$key" -backend-config=use_azuread_auth=true
case "$action" in
 plan|apply|destroy)
    flags=()
    if [[ $action == destroy ]]; then flags+=(-destroy); fi
    plan="$TF_DATA_DIR/review.tfplan"
    trap 'rm -f "$plan"' EXIT
    terraform plan -input=false -lock-timeout=5m "${flags[@]}" -out="$plan"
    if [[ $action != plan ]]; then
      if [[ ${APPROVED_KEY:-} != "$key" ]]; then
        read -r -p "Enter the full state key to confirm $action: " confirm
        [[ $confirm == "$key" ]] || exit 3
      fi
      terraform apply -lock-timeout=5m "$plan"
    fi ;;
 drift) terraform plan -detailed-exitcode -input=false ;;
 output) terraform output ;;
 *) exit 2 ;;
esac
