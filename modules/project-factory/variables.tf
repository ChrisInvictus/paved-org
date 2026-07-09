variable "name" {
  description = "Human-readable project name; also seeds the project_id unless one is given"
  type        = string
}

variable "project_id" {
  description = "Explicit project ID. Default null appends a random suffix to `name` (project IDs are globally unique)."
  type        = string
  default     = null
}

variable "folder_id" {
  description = "Parent folder (folders/NNN). Workloads belong under the /workloads folder."
  type        = string
}

variable "billing_account" {
  description = "Billing account ID (XXXXXX-XXXXXX-XXXXXX)"
  type        = string
}

variable "baseline_apis" {
  description = "APIs enabled on every vended project before anyone asks"
  type        = list(string)
  default = [
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
  ]
}

variable "extra_apis" {
  description = "Workload-specific APIs, merged with the baseline"
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Labels merged with the factory's standard set"
  type        = map(string)
  default     = {}
}

variable "budget_amount" {
  description = <<-EOT
    Monthly budget guard in USD (null disables). Creating budgets requires the
    deployer to hold roles/billing.costsManager on the billing account — a
    human pre-grant, since the deployer cannot grant itself billing rights
    (bootstrap.md, trap 7 pattern).
  EOT
  type        = number
  default     = null
}

