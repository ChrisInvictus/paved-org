# project-factory

The vending machine. Answers the question every platform team eventually gets asked: *"how do you design project vending for a new business vertical?"* — with running code.

## What "pre-hardened" means here

A project vended by this module is born with:

| Property | Enforced by |
|---|---|
| No default VPC (and its 0.0.0.0/0-adjacent firewall rules) | `auto_create_network = false` **and** the org policy `compute.skipDefaultNetworkCreation` — belt and suspenders |
| No default-SA Editor grant | org policy `iam.automaticIamGrantsForDefaultServiceAccounts`, inherited |
| No service-account keys, ever | org policy `iam.disableServiceAccountKeyCreation`, inherited |
| No public IPs, no ACL sprawl, no public SQL, no out-of-directory IAM | the remaining org guardrails, inherited |
| Inside the audit boundary from second one | the org-level audit sink has `include_children = true` |
| Baseline APIs enabled | this module, at vend time |
| Attributable | mandatory `managed-by` / `vended-by` labels plus caller labels |
| Optional budget guard | per-project `google_billing_budget` with 50/90/100% thresholds |

Nothing above is a convention a workload team could forget or opt out of. The org policies are inherited and unremovable from below; the module supplies the rest. Paved road (easy defaults) driving on guardrails (enforced boundaries).

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | string | — | Project name; seeds the ID |
| `project_id` | string | `null` | Explicit ID; default appends a random suffix (IDs are globally unique) |
| `folder_id` | string | — | Parent folder — workloads vend under `/workloads`, never the org root |
| `billing_account` | string | — | Billing account to link |
| `baseline_apis` | list | resource manager, service usage, IAM, logging, monitoring | Enabled on every vend |
| `extra_apis` | list | `[]` | Workload-specific additions |
| `labels` | map | `{}` | Merged with the factory's standard labels |
| `budget_amount` | number | `null` | Monthly USD budget guard; `null` disables |
| `budget_notification_email` | string | `null` | Alert recipient (variable, never committed) |

## Outputs

`project_id` · `project_number` · `enabled_apis`

## Permissions the caller (the pipeline deployer) needs

- `roles/resourcemanager.projectCreator` on the target folder
- `roles/billing.user` on the billing account (to link projects)
- `roles/billing.costsManager` on the billing account (only if using `budget_amount`)

All three are human pre-grants — the deployer cannot grant itself billing or project-creation rights (see `docs/bootstrap.md`, trap 7 pattern). The creator automatically becomes owner of the vended project, which is what lets the pipeline manage resources inside it with no further org-level privilege.
