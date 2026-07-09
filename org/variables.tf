variable "org_id" {
  description = "Numeric GCP organization ID. Find it with: gcloud organizations list"
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id must be the numeric ID, not the domain."
  }
}

variable "directory_customer_id" {
  description = "Cloud Identity directory customer ID (C...), used by iam.allowedPolicyMemberDomains."
  type        = string

  validation {
    condition     = can(regex("^C[a-z0-9]+$", var.directory_customer_id))
    error_message = "directory_customer_id should look like 'C0abc12de'."
  }
}

variable "seed_project_id" {
  description = "Bootstrap project hosting the WIF pool, deployer SA, and state bucket"
  type        = string
}

variable "github_repository" {
  description = "GitHub repo (owner/name, EXACT canonical capitalization) allowed to assume the deployer identity"
  type        = string
}

variable "state_bucket" {
  description = "GCS bucket holding Terraform state"
  type        = string
}
