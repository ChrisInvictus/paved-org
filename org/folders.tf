# Folder hierarchy — the org's blast-radius boundaries.
#
#   organizations/{org}
#   ├── workloads/   projects vended by the project factory
#   └── sandbox/     human experimentation; where any future policy
#                    exception would be scoped (never at the org root)

resource "google_folder" "workloads" {
  display_name        = "workloads"
  parent              = "organizations/${var.org_id}"
  deletion_protection = false # demo-scale org; true in production
}

resource "google_folder" "sandbox" {
  display_name        = "sandbox"
  parent              = "organizations/${var.org_id}"
  deletion_protection = false
}
