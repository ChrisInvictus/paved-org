output "guardrails_applied" {
  description = "The enforced AI-guardrail configuration at this target, for audit and evidence"
  value = {
    target               = var.target_id
    restrict_ai_services = var.enforce_restrict_ai_services ? var.denied_ai_services : []
    no_public_notebooks  = var.enforce_no_public_notebooks
    allowed_locations    = var.allowed_locations
    require_cmek         = var.enforce_require_cmek ? var.cmek_required_services : []
  }
}
