output "project_id" {
  description = "The vended demo project"
  value       = module.demo_project.project_id
}

output "artifact_registry" {
  description = "Where to push the app image (phase 1 → build step)"
  value       = "${var.region}-docker.pkg.dev/${module.demo_project.project_id}/${google_artifact_registry_repository.app.repository_id}"
}

output "lb_ip" {
  description = "Point the demo DNS A record here (phase 2)"
  value       = try(google_compute_global_address.lb[0].address, "(phase 2 — not yet deployed)")
}

output "demo_url" {
  description = "The IAP-fronted front door"
  value       = local.deploy ? "https://${var.demo_domain}" : "(phase 2 — not yet deployed)"
}
