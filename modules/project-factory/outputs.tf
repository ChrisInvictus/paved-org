output "project_id" {
  description = "ID of the vended project"
  value       = google_project.this.project_id
}

output "project_number" {
  description = "Numeric project number (needed for service-agent identities)"
  value       = google_project.this.number
}

output "enabled_apis" {
  description = "APIs enabled at vend time"
  value       = sort(tolist(local.apis))

  depends_on = [google_project_service.baseline]
}
