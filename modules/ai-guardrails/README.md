# ai-guardrails

Org-policy guardrails for AI workloads — the prevention half of this repo's AI
story. The risks [CloudCanary](https://github.com/ChrisInvictus/CloudCanary)
*detects* become, where org policy can reach them, structurally impossible.
Companion to the [MCP trust-boundary threat model](../../docs/threat-models/mcp-trust-boundaries.md).

Every constraint this module applies is a **Google-managed (canned) org policy
constraint, verified present against a live organization** before the module was
written. No invented constraint names; the module's claims are checkable against
`GET /v2/{parent}/constraints`.

## The loop this closes

| Risk | Threat model | CloudCanary detects | This module prevents |
|---|---|---|---|
| Shadow AI — Vertex/Gemini enabled where unsanctioned | B2/B3, LLM03 | `ai-apis` adoption signal | `gcp.restrictServiceUsage` denies the AI surface at that scope |
| Internet-facing AI development surface | B3 (exposure) | *(compute/firewall signals, indirectly)* | `ainotebooks.restrictPublicIp` |
| Model data in unapproved regions | B3 (custody) | — | `gcp.resourceLocations` (opt-in, explicit regions) |
| AI data under Google-managed keys only | B3 (custody) | — | `gcp.restrictNonCmekServices` (opt-in) |

The adoption row is the pairing at its clearest: at scopes where AI is
sanctioned, CloudCanary's signal is a welcome heads-up; at scopes where this
module denies the services, the same event is an *error at enablement time* and
the alert should never fire. Guardrails stop what you've predicted; the canary
catches what you haven't.

## What this module deliberately does not do

- **Restrict who holds `roles/aiplatform.admin`.** Bounding role-holding is IAM
  deny-policy territory, not org policy. Until an IAM deny policy is warranted,
  CloudCanary's `ai-iam` signal is the compensating **detective** control — every
  `aiplatform.*` grant is drift-alerted, so the allowlist question is answered by
  review rather than silently unenforced. Named here so the gap is a decision,
  not an omission.
- **See model inference.** Prompt injection and tool-output poisoning (threat
  model **B5**) happen inside the host application's reasoning loop. No
  infrastructure constraint observes them — which is the threat model's central
  thesis about what is genuinely new here.

## Inputs

| Name | Type | Default | Purpose |
|---|---|---|---|
| `target_id` | string | — | Policy parent: `organizations/NNN`, `folders/NNN`, `projects/ID` |
| `enforce_restrict_ai_services` | bool | `false` | Deny AI services at this scope (turn on where AI is unsanctioned) |
| `denied_ai_services` | list | aiplatform, generativelanguage, notebooks | The denied surface |
| `enforce_no_public_notebooks` | bool | `true` | No external IPs on Workbench/notebooks |
| `allowed_locations` | list | `[]` | AI resource residency (empty = not applied) |
| `enforce_require_cmek` | bool | `false` | CMEK requirement for regulated estates |
| `cmek_required_services` | list | aiplatform, notebooks | Services under the CMEK rule |

## Outputs

`guardrails_applied` — the enforced configuration, for audit and evidence.

## Usage

```hcl
# Deny AI in the sandbox — experimentation happens on sanctioned paths only.
module "sandbox_ai_guardrails" {
  source    = "../ai-guardrails"
  target_id = "folders/${var.sandbox_folder_id}"

  enforce_restrict_ai_services = true # AI not sanctioned here
  # no-public-notebooks defaults on; residency and CMEK stay off
}

# Govern AI in /workloads — allowed, but never on a public notebook,
# and only in US regions.
module "workloads_ai_guardrails" {
  source    = "../ai-guardrails"
  target_id = "folders/${var.workloads_folder_id}"

  allowed_locations = ["in:us-locations"]
}
```

Applied at a folder, a project vended by the
[project factory](../project-factory/) into it is born with these guardrails the
same way it's born with no default network — one more thing that's true before
the first API call.

## Design notes

- **Deny-list, not allowlist, for services.** `gcp.restrictServiceUsage` here
  denies the AI surface specifically; this module governs AI adoption, not the
  whole service catalog. An estate-wide service allowlist is a bigger decision
  that belongs to the org baseline, not an AI module.
- **Secure-by-default where the default is free; opt-in where it costs.**
  No-public-notebooks defaults on (no operational cost). Residency and CMEK are
  explicit choices because they constrain real workflows and add key lifecycle.
- **Roadmap.** The `ainotebooks.*` family has seven more constraints (root
  access, file downloads, terminal, VPC restrictions, upgrade schedules) —
  candidates as the AI surface here grows. Custom constraints (CEL) for
  Vertex endpoint IAM are the next step beyond canned coverage.
