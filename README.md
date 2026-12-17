# Azure enterprise landing zone

[![Terraform validation](https://github.com/Jude-Clermont/azure-enterprise-landing-zone/actions/workflows/check.yml/badge.svg)](https://github.com/Jude-Clermont/azure-enterprise-landing-zone/actions/workflows/check.yml)

A UK platform built with custom AzureRM modules. Start with two private spokes in UK South and add inspection, hybrid connectivity and governance as separate deployments. UK West is an independent regional deployment.

**[Deploy the platform](DEPLOY.md) · [Choose a firewall](modules/firewall/README.md) · [CCoE and assurance](CCOE.md)**

```mermaid
flowchart TD
  S1[Workload spoke] -->|Default route| FW[Azure Firewall in hub]
  S2[Second spoke] -->|Default route| FW
  FW -->|Approved HTTPS| Web[Internet]
  FW --> Logs[Log Analytics]
  Site[On-premises] --> Gate[VPN or ExpressRoute]
  Gate --> Hub[Hub VNet]
  Hub --- FW
  Hub --- DNS[DNS Private Resolver]
  Hub --- B[Bastion]
  S1 --> PE[Private Blob endpoint]
```

| Profile | Spokes | Firewall when selected | Log retention |
|---|---:|---|---:|
| lab | 2 | Basic | 30 days |
| standard | 3 | Standard | 60 days |
| enterprise | 4 | Premium | 90 days |

Profiles select defaults. They do not switch on billable gateways, firewalls or inspection automatically. Choose the profile independently of organisation size. Read the [firewall decision guide](modules/firewall/README.md) before estimating cost.

| Deployment | What it owns |
|---|---|
| [network](modules/network) | Hub, peering, spoke subnets, NSGs, private DNS, logging and optional DDoS |
| [governance](modules/governance) | Policy initiative, assignments, optional management groups and reader RBAC |
| [firewall](modules/firewall) | Firewall Policy, routes, application and network rules, diagnostics |
| [hybrid](modules/hybrid) | VPN, circuit attachment, resolver and Bastion |
| [edge](modules/edge) | Optional HTTPS Application Gateway WAF and global Front Door |
| [workloads](modules/workloads) | Private Blob endpoint and optional Linux VM |

This reference uses one resource group per environment and region in an existing subscription. A hierarchy can organise additional subscriptions. It does not distribute resources across them automatically. No automatic failover or government accreditation is implied.

## Contribute

Fork this repository, branch from main and submit a pull request with the intended behaviour, test evidence, cost impact and rollback steps. Keep customer identifiers, real network ranges, keys, plans and state out of contributions. Run bash check.sh in a clean checkout. Validation uses a mock Azure provider for the tests. Live deployments require separate verification.
