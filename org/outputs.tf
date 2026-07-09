output "workloads_folder_id" {
  description = "Folder where the project factory vends workload projects"
  value       = google_folder.workloads.name # format: folders/123456789
}

output "sandbox_folder_id" {
  description = "Folder for human experimentation"
  value       = google_folder.sandbox.name
}
