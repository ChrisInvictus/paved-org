# Act 3 — THE WORKLOAD. Zero trust in action:
#
#   internet ──> global HTTPS LB ──> IAP (identity check, BeyondCorp
#   lineage — Google's ZTNA) ──> serverless NEG ──> Cloud Run
#
# No VPN. No public ingress to the app itself (Cloud Run only accepts
# traffic from the load balancer). Every request is identity-checked at
# the edge; the app receives the IAP-asserted identity as a header and
# prints it — the demo IS the assertion.

# ── Read the org layer's outputs (folder IDs) from its state ─────────
data "terraform_remote_state" "org" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "org"
  }
}

# ── Vend the project through the factory: the paved road in use ──────
module "demo_project" {
  source = "../../modules/project-factory"

  name            = "paved-org-demo"
  folder_id       = data.terraform_remote_state.org.outputs.workloads_folder_id
  billing_account = var.billing_account

  extra_apis = [
    "run.googleapis.com",
    "compute.googleapis.com",
    "artifactregistry.googleapis.com",
    "iap.googleapis.com",
    "cloudbuild.googleapis.com",
  ]

  labels = {
    workload = "iap-demo"
    act      = "3"
  }

  # ~$18/mo LB + scale-to-zero Cloud Run; guard well above expected spend
  budget_amount = 25
}

locals {
  project_id = module.demo_project.project_id
  deploy     = var.app_image != "" # phase 2 gate — see variables.tf
  # IAP's Google-managed service agent (provisioned lazily — trap 9
  # lesson 2 applies; a first-apply race here is cured by re-running).
  iap_agent = "serviceAccount:service-${module.demo_project.project_number}@gcp-sa-iap.iam.gserviceaccount.com"
}

# ── Phase 1: somewhere for the image to live ─────────────────────────
resource "google_artifact_registry_repository" "app" {
  depends_on = [module.demo_project] # wait for API enablement, not just project creation
  #checkov:skip=CKV_GCP_84: CMEK on a demo image registry adds a KMS keyring and key lifecycle for zero threat-model benefit at this scale; production registries holding sensitive images should use CMEK
  project       = local.project_id
  location      = var.region
  repository_id = "demo"
  format        = "DOCKER"
  description   = "Demo app images (built once, referenced by tag)"
}

# ── Phase 2: the workload (created only once app_image is set) ───────
resource "google_cloud_run_v2_service" "app" {
  count = local.deploy ? 1 : 0

  project  = local.project_id
  name     = "iap-demo"
  location = var.region

  # The app is unreachable except through the load balancer — IAP is
  # not a suggestion, it is the only door.
  ingress = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    containers {
      image = var.app_image
    }
    scaling {
      min_instance_count = 0 # scale-to-zero: the free-tier story
      max_instance_count = 1
    }
  }
}

# Only IAP's service agent may invoke the service. Deliberately NOT
# allUsers — which the org's domain-restriction guardrail would refuse
# anyway. The platform and the design agree.
resource "google_cloud_run_v2_service_iam_member" "iap_invoker" {
  count = local.deploy ? 1 : 0

  project  = local.project_id
  location = var.region
  name     = google_cloud_run_v2_service.app[0].name
  role     = "roles/run.invoker"
  member   = local.iap_agent
}

# ── The one paid component: global external HTTPS LB (~$18/mo) ───────
resource "google_compute_global_address" "lb" {
  count = local.deploy ? 1 : 0

  project = local.project_id
  name    = "iap-demo-ip"
}

resource "google_compute_region_network_endpoint_group" "run_neg" {
  count = local.deploy ? 1 : 0

  project               = local.project_id
  name                  = "iap-demo-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = google_cloud_run_v2_service.app[0].name
  }
}

resource "google_compute_backend_service" "app" {
  count = local.deploy ? 1 : 0

  project               = local.project_id
  name                  = "iap-demo-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"

  backend {
    group = google_compute_region_network_endpoint_group.run_neg[0].id
  }

  iap {
    enabled = true # Google-managed OAuth; no client/secret to store
  }
}

resource "google_compute_managed_ssl_certificate" "app" {
  count = local.deploy ? 1 : 0

  project = local.project_id
  name    = "iap-demo-cert"

  managed {
    domains = [var.demo_domain]
  }
}

resource "google_compute_url_map" "app" {
  count = local.deploy ? 1 : 0

  project         = local.project_id
  name            = "iap-demo-urlmap"
  default_service = google_compute_backend_service.app[0].id
}

resource "google_compute_target_https_proxy" "app" {
  count = local.deploy ? 1 : 0

  project          = local.project_id
  name             = "iap-demo-proxy"
  url_map          = google_compute_url_map.app[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.app[0].id]
}

resource "google_compute_global_forwarding_rule" "app" {
  count = local.deploy ? 1 : 0

  project               = local.project_id
  name                  = "iap-demo-fr"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].address
  port_range            = "443"
  target                = google_compute_target_https_proxy.app[0].id
}

# ── Who gets through the door (from a variable — never committed) ────
resource "google_iap_web_backend_service_iam_member" "access" {
  for_each = local.deploy ? toset(var.iap_members) : toset([])

  project             = local.project_id
  web_backend_service = google_compute_backend_service.app[0].name
  role                = "roles/iap.httpsResourceAccessor"
  member              = each.value
}
