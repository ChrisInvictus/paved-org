variable "target_id" {
  description = <<-EOT
    Where these guardrails apply, as an org-policy parent — "organizations/NNN",
    "folders/NNN", or "projects/ID". Applied at a folder (e.g. /sandbox to deny
    AI there, or /workloads to govern it), the constraints inherit downward like
    the rest of the org baseline; the project factory can pass a vended project
    for per-project opt-in.
  EOT
  type        = string
}

variable "enforce_restrict_ai_services" {
  description = "Deny the AI service surface at this scope (shadow-AI prevention). Turn on where AI work is NOT sanctioned; leave off where it is."
  type        = bool
  default     = false
}

variable "denied_ai_services" {
  description = "AI services denied when enforce_restrict_ai_services is on. gcp.restrictServiceUsage expects service names."
  type        = list(string)
  default = [
    "aiplatform.googleapis.com",
    "generativelanguage.googleapis.com",
    "notebooks.googleapis.com",
  ]
}

variable "enforce_no_public_notebooks" {
  description = "Deny external IPs on Vertex Workbench / notebook instances (ainotebooks.restrictPublicIp). On by default — the AI-development surface's version of the org's no-public-VM stance."
  type        = bool
  default     = true
}

variable "allowed_locations" {
  description = <<-EOT
    Regions AI resources may live in (gcp.resourceLocations value groups or
    region names, e.g. ["in:us-locations"] or ["us-east1", "us-central1"]).
    Empty (the default) applies no residency constraint — residency is a policy
    the operator states explicitly, not a default this module guesses.
  EOT
  type        = list(string)
  default     = []
}

variable "enforce_require_cmek" {
  description = <<-EOT
    Require customer-managed encryption keys for the services below
    (gcp.restrictNonCmekServices). Off by default: CMEK adds a KMS keyring and
    rotation lifecycle that is pure operational surface at demo scale — the same
    documented-and-deferred stance the factory takes on registry CMEK. Turn on
    for regulated estates.
  EOT
  type        = bool
  default     = false
}

variable "cmek_required_services" {
  description = "Services that must use CMEK when enforce_require_cmek is on."
  type        = list(string)
  default = [
    "aiplatform.googleapis.com",
    "notebooks.googleapis.com",
  ]
}
