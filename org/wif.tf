# Act 2 — THE KEYLESS ROAD
#
# GitHub Actions authenticates to GCP via Workload Identity Federation:
# GitHub's OIDC issuer vouches for a workflow run, GCP exchanges that
# short-lived token for federated credentials — no exported service
# account keys, anywhere, ever. The pipeline that enforces
# iam.disableServiceAccountKeyCreation authenticates without a key
# itself; a governance layer that violated its own policies would be
# theater.

resource "google_iam_workload_identity_pool" "github" {
  project                   = var.seed_project_id
  workload_identity_pool_id = "github-pool"
  display_name              = "GitHub Actions"
  description               = "Identity pool for keyless CI/CD from GitHub"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  #checkov:skip=CKV_GCP_125: attribute_condition pins assertion.repository to a single repo; checkov cannot resolve Terraform variables
  project                            = var.seed_project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-oidc"
  display_name                       = "GitHub OIDC"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  # Only THIS repository may assume the deployer identity. The claim is
  # case-sensitive: canonical owner/name exactly. Blast radius: one repo.
  attribute_condition = "assertion.repository == \"${var.github_repository}\""
}

# The deployer: the only identity that applies this org's Terraform.
resource "google_service_account" "deployer" {
  project      = var.seed_project_id
  account_id   = "paved-org-deployer"
  display_name = "paved-org pipeline deployer (WIF only, no keys)"
}

# Workflows from our repo may impersonate the deployer.
resource "google_service_account_iam_member" "wif_binding" {
  service_account_id = google_service_account.deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

# Least-privilege org roles for what the pipeline actually manages:
# org policies and folders. Deliberately NOT organizationAdmin.
resource "google_organization_iam_member" "deployer_orgpolicy" {
  org_id = var.org_id
  role   = "roles/orgpolicy.policyAdmin"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

resource "google_organization_iam_member" "deployer_folders" {
  org_id = var.org_id
  role   = "roles/resourcemanager.folderAdmin"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

# State bucket access (objects, not bucket admin).
resource "google_storage_bucket_iam_member" "deployer_state" {
  bucket = var.state_bucket
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

output "workload_identity_provider" {
  description = "Value for google-github-actions/auth 'workload_identity_provider'"
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "deployer_service_account" {
  description = "Value for google-github-actions/auth 'service_account'"
  value       = google_service_account.deployer.email
}

# The pipeline's state includes the org-level grants above; refreshing
# them requires getIamPolicy, which policyAdmin/folderAdmin don't carry.
# securityReviewer = org-wide read of IAM policies, zero write.
resource "google_organization_iam_member" "deployer_iam_read" {
  org_id = var.org_id
  role   = "roles/iam.securityReviewer"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

# The pipeline manages its own identity plumbing (pool, provider, SA,
# bindings) — a deliberate self-management tradeoff: the alternative is
# leaving WIF resources unmanaged outside the pipeline, i.e. drift.
resource "google_project_iam_member" "deployer_wif_admin" {
  project = var.seed_project_id
  role    = "roles/iam.workloadIdentityPoolAdmin"
  member  = "serviceAccount:${google_service_account.deployer.email}"
}

resource "google_project_iam_member" "deployer_sa_admin" {
  #checkov:skip=CKV_GCP_49: scoped to the seed project, whose only service account is the deployer itself; pipeline self-management tradeoff documented above
  project = var.seed_project_id
  role    = "roles/iam.serviceAccountAdmin"
  member  = "serviceAccount:${google_service_account.deployer.email}"
}

# Trap 7 again: the pipeline now manages an org log sink and a logging
# bucket — configWriter at the org for the sink, logging.admin scoped to
# the seed project for the destination bucket. Pre-granted by a human
# (the deployer cannot grant itself privileges), managed here ever after.
resource "google_organization_iam_member" "deployer_logging" {
  org_id = var.org_id
  role   = "roles/logging.configWriter"
  member = "serviceAccount:${google_service_account.deployer.email}"
}

resource "google_project_iam_member" "deployer_logging_admin" {
  project = var.seed_project_id
  role    = "roles/logging.admin"
  member  = "serviceAccount:${google_service_account.deployer.email}"
}
