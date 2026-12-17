#!/usr/bin/env bash
set -euo pipefail
: "${ARM_SUBSCRIPTION_ID:?}" "${STATE_ACCOUNT:?}" "${STATE_CONTAINER:?}" "${RUNNER_IP:?single public IPv4}"
[[ $(az account show --query id -o tsv) == "$ARM_SUBSCRIPTION_ID" ]] || exit 1
rg="rg-state-$STATE_ACCOUNT"
az group create -n "$rg" -l uksouth -o none
az storage account create -g "$rg" -n "$STATE_ACCOUNT" -l uksouth --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false --default-action Deny --bypass None -o none
az storage account network-rule add -g "$rg" --account-name "$STATE_ACCOUNT" --ip-address "$RUNNER_IP" -o none
az storage account blob-service-properties update -g "$rg" -n "$STATE_ACCOUNT" --enable-versioning true --enable-delete-retention true --delete-retention-days 14 -o none
az storage container create --account-name "$STATE_ACCOUNT" --name "$STATE_CONTAINER" --auth-mode login -o none
