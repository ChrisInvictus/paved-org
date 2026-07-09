# Act 1 — the vending machine.
#
# Every project this module vends is hardened before its first API call:
#
#   no default network      auto_create_network = false here, AND
#                           compute.skipDefaultNetworkCreation at the org —
#                           belt and suspenders on purpose
#   no default-SA Editor    iam.automaticIamGrantsForDefaultServiceAccounts,
#                           inherited from the org root
#   audit logging           the org-level sink (org/logging.tf) has
#                           include_children = true; vended projects are
#                           born inside the audit boundary
#   baseline APIs           enabled below, so day-one work never starts
#                           with an API-enablement scavenger hunt
#   labels                  every vended project is attributable
#   budget guard            optional per-project budget (see variables.tf
#                           for the billing pre-grant it requires)
#
# Blast radius note: the module vends into a folder, never the org root —
# a misbehaving workload's maximum scope is its own project, inside a
# folder whose guardrails it cannot loosen.

terraform {
  required_version = ">= 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

resource "random_id" "suffix" {
  byte_length = 2
}

locals {
  project_id = coalesce(var.project_id, "${var.name}-${random_id.suffix.hex}")
  apis       = toset(concat(var.baseline_apis, var.extra_apis))
}

resource "google_project" "this" {
  #checkov:skip=CKV2_GCP_5: audit logging is enforced ABOVE the project — the org-level sink (org/logging.tf) has include_children=true, so vended projects are born inside the audit boundary; per-project audit configs would be 100 copies of what the org root states once
  name            = var.name
  project_id      = local.project_id
  folder_id       = var.folder_id
  billing_account = var.billing_account

  # Redundant with the org policy by design: if this module is ever used
  # in an org without the guardrail, the paved road still paves.
  auto_create_network = false

  labels = merge(
    {
      managed-by = "paved-org"
      vended-by  = "project-factory"
    },
    var.labels,
  )

  deletion_policy = "DELETE" # demo-scale; production wants PREVENT
}

resource "google_project_service" "baseline" {
  for_each = local.apis

  project            = google_project.this.project_id
  service            = each.value
  disable_on_destroy = false
}

# Optional per-project budget guard. Requires billingbudgets API on the
# seed project (quota project for the call) and billing.costsManager on
# the billing account for the deployer.
resource "google_billing_budget" "guard" {
  count = var.budget_amount == null ? 0 : 1

  billing_account = var.billing_account
  display_name    = "budget-${local.project_id}"

  budget_filter {
    projects = ["projects/${google_project.this.number}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 0.9
  }
  threshold_rules {
    threshold_percent = 1.0
  }
}
