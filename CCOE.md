# Cloud Centre of Excellence operating guide

The CCoE maintains the standards and reusable modules. Platform engineering deploys the shared network. Workload teams own their data, availability and operations. The risk owner accepts residual risk. Security reviews access and exceptions independently.

| Organisation | Starting point | Decision before go-live |
|---|---|---|
| Small | Lab for evaluation, Standard when DNS proxy is required | Record a second reviewer, a budget and a recovery contact |
| Medium | Standard with shared hub, separate production state and identity | Test hybrid routes, split duties and agree log retention |
| Large | Enterprise with delegated groups and regional deployments | Allocate non-overlapping address space and separate platform subscriptions |
| Government | Select features from threat model and classification | Obtain departmental assurance, data owner approval and documented incident procedures |

## Control and evidence register

| Objective | Supplied control | Evidence and remaining owner action |
|---|---|---|
| NCSC data in transit and external interface protection | HTTPS rules, WAF option, private Blob endpoint | Network team tests denied flows, DNS and certificate renewal |
| NCSC separation and secure administration | Spoke NSGs, optional Bastion, group RBAC | Identity team enforces MFA, PIM, break-glass tests and access reviews |
| NCSC audit information and operational security | Firewall logs, policy initiative and CI tests | SOC configures alert routing, incident exercises and restricted log readers |
| NCSC resilience and governance | Separate regional state and optional hierarchy | Service owner agrees RTO/RPO, backup, restore and regional failover tests |
| UK GDPR minimisation and storage limitation | Sample retention settings, restricted storage | Data owner documents purpose, lawful basis, retention, deletion and access requests |
| UK GDPR integrity, confidentiality and accountability | Entra state access and private workload connectivity | DPO advises on DPIA, processors, transfers, breach handling and inspection scope |

This is a partial control mapping. UK region selection does not establish data residency for every service. Assess telemetry, support access, global services and international transfers before processing personal data. No compliance or accreditation is asserted.

## Change and exception process

1. Record service owner, purpose, data classification, region, address allocation, budget, recovery objectives and support rota.
2. Request a subscription from the billing owner. Review inherited policies before associating an existing subscription. The sample initiative applies to the platform resource group only.
3. Start in audit. Inspect missing Owner tags, UK location exceptions and storage findings. Correct resources in code before enabling enforcement. Some Azure-managed resources cannot carry tags. Test exemptions in a sandbox first.
4. Document each exception with policy reference, narrow scope, justification, compensating control, risk approver and expiry. Review monthly. Remove expired exceptions and rerun assessment.
5. Review spend and drift weekly, privileged access quarterly and restore evidence after each exercise. On suspected exposure isolate access, preserve evidence, involve security and privacy leads and assess reporting obligations.

[Microsoft CCoE](https://learn.microsoft.com/azure/cloud-adoption-framework/organize/cloud-center-of-excellence) · [NCSC cloud security principles](https://www.ncsc.gov.uk/collection/cloud/the-cloud-security-principles) · [ICO guidance](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/data-protection-principles/)
