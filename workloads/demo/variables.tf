
variable "billing_account" {
  description = "Billing account ID for the vended project"
  type        = string
}

variable "state_bucket" {
  description = "GCS bucket holding Terraform state (used to read the org layer's outputs)"
  type        = string
}

variable "demo_domain" {
  description = <<-EOT
    Hostname for the IAP-fronted demo (e.g. demo.<your-domain>). Supplied via
    a GitHub Actions SECRET, not a variable: workflow logs print env blocks,
    and logs become public with the repo. No real domains in committed code.
  EOT
  type        = string
}

variable "iap_members" {
  description = <<-EOT
    Principals allowed through IAP, e.g. ["user:admin@your-domain"]. Supplied
    via a GitHub Actions SECRET for the same log-visibility reason. Rule: no
    real user emails in committed IAP policies — this variable is the rule.
  EOT
  type        = list(string)
}

variable "app_image" {
  description = <<-EOT
    Container image for the demo app. Empty string = deploy nothing but the
    vended project + Artifact Registry (phase 1); set to the built image path
    to deploy the workload (phase 2). Two phases because the image cannot be
    built before the registry exists.
  EOT
  type        = string
  default     = ""
}

variable "region" {
  description = "Region for Cloud Run and Artifact Registry"
  type        = string
  default     = "us-east1"
}
