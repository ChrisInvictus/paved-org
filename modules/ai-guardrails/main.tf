# AI guardrails — the prevention half of this repo's AI story.
#
# CloudCanary's WATCH_AI_WORKLOADS *detects* AI-workload risk signals; this
# module makes the preventable ones impossible — the same prevent/detect pairing
# the whole project is built on, applied to the newest workload class. Companion
# to docs/threat-models/mcp-trust-boundaries.md.
#
# Every constraint below is a Google-managed (canned) org policy constraint,
# verified present against a live organization before this module was written —
# constraint names are ground truth, not plausible guesses:
#
#   gcp.restrictServiceUsage       deny AI services where they are not
#                                  sanctioned — the guardrail form of
#                                  CloudCanary's "AI API enabled" adoption
#                                  signal. Shadow AI becomes unrepresentable
#                                  at scopes where it is denied.
#                                  → threat model B2/B3, OWASP LLM03.
#
#   ainotebooks.restrictPublicIp   no internet-facing Workbench/notebook
#                                  instances — the AI-development surface's
#                                  version of compute.vmExternalIpAccess.
#                                  → threat model B3 (exposure).
#
#   gcp.resourceLocations          AI resources only in approved regions —
#                                  where model artifacts and training data
#                                  may live. → threat model B3 (custody).
#
#   gcp.restrictNonCmekServices    optional CMEK requirement for regulated
#                                  estates; off by default at demo scale,
#                                  same documented-and-deferred stance the
#                                  factory takes on registry CMEK.
#                                  → threat model B3 (custody).
#
# What org policy deliberately does NOT cover here — named, not omitted:
#   - Restricting who may hold roles/aiplatform.admin is IAM-deny territory,
#     not org policy. Until an IAM deny policy is warranted, CloudCanary's
#     ai-iam signal is the compensating detective control (see README).
#   - Model *inference* risks — prompt injection, tool-output poisoning
#     (threat model B5) — live in the host application. No infrastructure
#     constraint sees them; the threat model's thesis is precisely that this
#     boundary is the new one.

terraform {
  required_version = ">= 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

# ---------------------------------------------------------- shadow-AI prevention
# Deny the AI service surface at scopes where AI work is not sanctioned.
# Applied to /sandbox (or any non-AI folder), enabling Vertex there stops being
# an alert and becomes an error. Deliberately a DENY list of AI services, not an
# allowlist of everything else — this module governs AI adoption, not the whole
# service catalog.
resource "google_org_policy_policy" "restrict_ai_services" {
  count = var.enforce_restrict_ai_services ? 1 : 0

  name   = "${var.target_id}/policies/gcp.restrictServiceUsage"
  parent = var.target_id

  spec {
    rules {
      values {
        denied_values = var.denied_ai_services
      }
    }
  }
}

# ------------------------------------------------------- no public AI notebooks
# Workbench/notebook instances are the AI-development surface most likely to
# hold credentials, training data, and model access in one place. Boolean
# constraint: no external IPs on them, ever, at this scope.
resource "google_org_policy_policy" "no_public_ai_notebooks" {
  count = var.enforce_no_public_notebooks ? 1 : 0

  name   = "${var.target_id}/policies/ainotebooks.restrictPublicIp"
  parent = var.target_id

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# ---------------------------------------------------------------- data residency
# Where AI resources may physically live. Empty list = constraint not applied
# (count gate), so residency is opt-in with explicit regions — the operator
# states the policy rather than inheriting a guess.
resource "google_org_policy_policy" "ai_resource_locations" {
  count = length(var.allowed_locations) > 0 ? 1 : 0

  name   = "${var.target_id}/policies/gcp.resourceLocations"
  parent = var.target_id

  spec {
    rules {
      values {
        allowed_values = var.allowed_locations
      }
    }
  }
}

# ------------------------------------------------------------------ CMEK (opt-in)
# Require customer-managed keys for the listed AI services. Off by default:
# CMEK adds a KMS keyring + rotation lifecycle that is pure operational surface
# until there is regulated data to protect.
resource "google_org_policy_policy" "require_ai_cmek" {
  count = var.enforce_require_cmek ? 1 : 0

  name   = "${var.target_id}/policies/gcp.restrictNonCmekServices"
  parent = var.target_id

  spec {
    rules {
      values {
        denied_values = var.cmek_required_services
      }
    }
  }
}
