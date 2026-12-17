# Operator guide

## First run

Use an isolated Azure subscription, Bash, Azure CLI and Terraform 1.12.2. Register Microsoft.Network, Microsoft.Storage, Microsoft.Compute, Microsoft.OperationalInsights, Microsoft.Insights, Microsoft.PolicyInsights and Microsoft.Cdn as needed. Review prices and quotas first. Resource creation incurs charges. Use a dedicated identity with rights only for the selected resources. Governance additionally needs policy permissions, management group rights for hierarchy changes and role assignment rights for RBAC.

1. Clone the repository and run `bash check.sh` before authenticating. Inspect the generated provider lock file and retain it in your controlled deployment copy.
2. Run `az login` and select the intended subscription with `az account set --subscription YOUR_SUBSCRIPTION`. Verify with `az account show`.
3. Use a unique state account per trust boundary and a dedicated private container per environment. The optional bootstrap creates a public endpoint with default-deny IP filtering for a fixed external IP. Start with Storage Blob Data Contributor at the appropriate scope, or grant it at account scope after creation and retry container creation. For private networks provision a private endpoint and DNS separately and use a runner with line of sight. Never make state anonymously accessible.

```bash
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
export STATE_ACCOUNT=replacewithuniquename
export STATE_CONTAINER=tfdev
export RUNNER_IP=192.0.2.15 # replace with your public IPv4
bash bootstrap.sh
export TF_VAR_options='{"address_space":"10.64.0.0/16"}'
bash lz.sh dev lab network plan
bash lz.sh dev lab network apply
bash lz.sh dev lab governance plan
bash lz.sh dev lab governance apply
bash lz.sh dev lab firewall plan
bash lz.sh dev lab firewall apply
bash lz.sh dev lab workloads apply
```

Apply prompts for the full key after showing the plan. The firewall is chargeable even when idle. Use `bash lz.sh dev lab firewall output` for its private IP. Add hybrid and edge separately. Use the same address space and profile across deployments. Allocate a unique non-overlapping /16 for every connected environment and region. UK South defaults to 10.64.0.0/16 and UK West to 10.65.0.0/16. Set REGION=ukwest for the second region. Re-plan all dependent stacks after changing profile. Remove dependent resources before shrinking a network.

## State and recovery

Run `bash lz.sh prod enterprise firewall key` to see `prod/uksouth/firewall/azure-firewall-routes.tfstate`. The other suffixes are vnet-peering-dns, azure-policy-rbac, vpn-expressroute-resolver, waf-frontdoor and private-storage-vm. Each invocation reconfigures the backend with a distinct Terraform data directory. Do not run raw apply or switch deployments against a cached backend. Profiles deliberately share the same key within a deployment so upgrades retain ownership. Changing storage account, container or key requires an explicit state migration. Never point a new empty backend at an existing estate.

Azure Blob leases serialise writes per key. Serialise dependent components separately. Stop writers before restoring a blob version, preserve the current version, reconcile actual resources and review a fresh plan. Do not force unlock a live lease. PSKs and generated attributes can appear in state. Use Entra authentication, restricted data-plane access and access logging.

## Options

Supply only the options needed for each component, preserving the common address_space. Keep JSON files outside Git. Load with `export TF_VAR_options="$(cat /secure/component.json)"`. Removing an option may remove the corresponding resource.

| Component | Example options and prerequisites |
|---|---|
| network | ddos true attaches a paid protection plan. Set gateway_transit true only after gateway provisioning. Disable it before removal. |
| governance | enforce defaults to false. Set hierarchy true with parent_id for a delegated management group. subscriptions maps leaf names such as corporate to full subscription resource IDs. Moving subscriptions changes inherited permissions. reader_group_ids is a list of existing Entra group object IDs. |
| firewall | See [SKU and feature guide](modules/firewall/README.md). Default deny except the sample HTTPS allow rule. |
| hybrid | bastion and resolver are optional booleans. With resolver true, forward maps fully qualified zones ending in a dot to reachable DNS server IPs. Configure on-premises conditional forwarding to the inbound endpoint. |
| hybrid VPN | Set vpn true. For point-to-site add p2s with pool and public_ca (base64 certificate body). For site-to-site add site with ip, cidrs and psk from a protected secret store. Configure the peer separately. |
| hybrid circuit | Supply circuit_id of an authorised existing ExpressRoute circuit with private peering. Validate gateway SKU, availability zones, coexistence and route limits before applying. |
| edge | Supply origin as a reachable HTTPS hostname. Set gateway_tls with identity_id and Key Vault secret_id for an authorised listener certificate. Alternatively enable front_door for an approved public origin. These paths are independent. Global Front Door requires separate residency review. Restrict origins before exposure. |
| workloads | Provide ssh_public_key to include a private Ubuntu VM. Use Bastion and the matching local private key. Never put private key material in options. |

Example resolver configuration, using a documentation address to replace before deployment

```json
{"resolver":true,"bastion":true,"forward":{"corp.example.":"192.0.2.53"}}
```

## Acceptance and removal

Check peering is Connected both ways. Verify effective routes from the VM subnet and inspect firewall logs. From the VM, resolve the storage account's blob hostname and expect a private IP. Test HTTPS to learn.microsoft.com and a non-allowlisted host. Confirm the latter is blocked. Cross-spoke flows require both firewall authorisation and an explicit NSG exception. Private endpoint routes can bypass inspection. For hybrid connections review BGP routes and configure symmetric gateway return routes for the actual on-premises prefixes before admitting traffic. The example does not automatically inspect inbound gateway traffic.

Review Azure Policy compliance after assessment. Test denial only in a disposable scope. For clean-up use `bash lz.sh dev lab workloads destroy` and repeat for edge, firewall, hybrid, governance and finally network. Disable gateway_transit and review subscription moves first. Keep backend storage until all state and retention obligations have been reviewed.

## CI/CD

Use a private deployment copy for real environments. Never attach a privileged persistent runner to a public fork workflow. The public checks use no Azure credentials. Both manual deployment pipelines require main, select one component and default to plan. Review a separate plan before approving apply. Apply builds a fresh plan, so approval covers the job, not a previously signed plan. A drift run reports differences with exit code 2.

* GitHub Actions uses [deploy.yml](.github/workflows/deploy.yml). Create environments such as dev-plan, dev-apply, dev-destroy and dev-drift. Configure branch restrictions and required reviewers before granting federated identity access. Set ARM_CLIENT_ID, ARM_TENANT_ID, ARM_SUBSCRIPTION_ID, STATE_ACCOUNT and STATE_CONTAINER as environment variables and LZ_OPTIONS as a secret. Federate the exact environment subject. Use a network-connected ephemeral runner in a private copy for restricted state. Hosted runners cannot reach the sample IP allowlist by default. Output is suppressed to avoid publishing infrastructure details. For protected plan review use the CLI or restricted private logs.
* Azure DevOps uses [azure-pipelines.yml](azure-pipelines.yml). Create the landing-zone pool with Bash, Azure CLI and Terraform, protected environments as above and workload identity service connections named sc-lz-dev-plan etc. Define STATE_ACCOUNT, STATE_CONTAINER and secret LZ_OPTIONS (use {} when empty). Restrict each connection to its pipeline and trusted branch. Enforce approvals on apply and destroy. Use short jobs or refreshable federation for long gateway provisioning.

[Backend reference](https://developer.hashicorp.com/terraform/language/backend/azurerm) · [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/)
