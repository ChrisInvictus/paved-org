# Org-level audit trail — every admin action across the org, aggregated.
# Destination is a dedicated PROJECT-level log bucket in the seed project:
# custom log buckets can only exist under projects (org/folder levels have
# only the built-in _Default/_Required). The org sink writes via a
# Google-managed service agent that is provisioned lazily — the first
# grant to it can race its existence. See bootstrap.md trap 9.

resource "google_logging_project_bucket_config" "org_audit" {
  project        = "projects/${var.seed_project_id}"
  location       = "global"
  bucket_id      = "org-audit"
  retention_days = 30 # demo-scale; production wants 365+ and CMEK
}

resource "google_logging_organization_sink" "audit" {
  name             = "org-audit-sink"
  org_id           = var.org_id
  include_children = true # every folder and project, present and future
  destination      = "logging.googleapis.com/${google_logging_project_bucket_config.org_audit.id}"
  filter           = "logName:\"cloudaudit.googleapis.com\""
}

# Org sinks write via a Google-managed identity; it needs bucket-write
# on the destination project.
resource "google_project_iam_member" "audit_sink_writer" {
  project = var.seed_project_id
  role    = "roles/logging.bucketWriter"
  member  = google_logging_organization_sink.audit.writer_identity
}
