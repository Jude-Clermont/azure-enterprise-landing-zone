# Azure Firewall • selection and configuration

Use the repository root to supply the network context. Deploy network first, then run `bash lz.sh dev lab firewall plan`. Choose capabilities based on traffic, risk and cost. No profile is a guarantee of compliance.

| Capability | Basic | Standard | Premium |
|---|---|---|---|
| Example use | Light egress filtering | Shared hub with DNS forwarding | Inspected regulated workloads |
| Network and HTTPS host rules | Yes | Yes | Yes |
| Threat intelligence in this module | Alert only | Deny | Deny |
| Firewall DNS proxy and custom upstreams | Unsupported | Available | Available |
| IDPS | Unsupported | Unsupported | Alert by default, optional Deny |
| Outbound TLS inspection | Unsupported | Unsupported | Opt in with CA |
| Dedicated management subnet and IP | Required | Used for forced tunnel | Used for forced tunnel |

Basic has a documented ceiling of 250 Mbps. Measure sustained and burst traffic before selecting it. Each tier incurs hourly and traffic charges. The firewall stage is optional in a lab. Without it the private workload subnets have no general internet egress.

## Overrides

Place one object in the options field of your private settings file. The shell runner accepts a JSON **options object** via TF_VAR_options, without an outer options field.

```json
{"firewall_sku":"Standard","dns_proxy":true,"dns_servers":["192.0.2.53"],"web_allow":["learn.microsoft.com"]}
```

Replace the documentation IP with a reachable resolver. Set the client DNS to the firewall_ip output via DHCP or the client network configuration and renew leases. Proxy enablement alone does not reconfigure clients. Ensure the upstream can resolve linked private zones. For Basic use Azure-provided DNS or a separate resolver, omit dns_servers and set dns_proxy false.

```json
{"firewall_sku":"Premium","idps":"Alert","tls":{"identity_id":"<user-assigned-identity-resource-id>","secret_id":"<versionless-Key-Vault-secret-URI>"}}
```

Give the policy identity read access to the CA secret. Use a supported intermediate CA and deploy trust to managed clients first. Enable inspection only after privacy review. This configuration decrypts every host on web_allow. Separate exclusions before enabling it. Review false positives before changing idps to Deny. Inbound HTTPS belongs on a reverse proxy.

For a forced tunnel use Standard or Premium with force_tunnel true and upstream_ip set to an existing hub appliance with a working return path. Never point it back to this firewall. The management subnet stays independent. Validate routes before enabling. For private HTTPS provide private_https with source and destination CIDRs. Explicitly approve corresponding NSG traffic in network as well. No public DNAT is opened by default.

## Change safely

Review the plan for replacement, IP changes and downtime, especially when switching from Basic or changing management NICs. For critical services use a parallel hub and staged route cutover. Verify effective routes, DNS, an approved HTTPS request and a blocked destination. Check AZFWApplicationRule and AZFWNetworkRule in Log Analytics. Revert the configuration and re-plan to roll back. Never restore stale state to reverse a deployment.

[Microsoft SKU comparison](https://learn.microsoft.com/azure/firewall/choose-firewall-sku) · [Premium certificates](https://learn.microsoft.com/azure/firewall/premium-certificates) · [Forced tunnelling](https://learn.microsoft.com/azure/firewall/forced-tunneling) · [Pricing](https://azure.microsoft.com/pricing/details/azure-firewall/)
