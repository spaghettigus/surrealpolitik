output "service_url" {
  description = "HTTPS URL of the Cloud Run server (null during bootstrap before Cloud Run is enabled)."
  value       = try(google_cloud_run_v2_service.server[0].uri, null)
}

output "cloud_sql_connection_name" {
  description = "Cloud SQL instance connection name (project:region:instance)."
  value       = google_sql_database_instance.postgres.connection_name
}

output "service_account_email" {
  description = "Email address of the Cloud Run runtime service account."
  value       = google_service_account.server.email
}

output "artifact_registry_repository" {
  description = "Docker image repository path in Artifact Registry."
  value       = "${google_artifact_registry_repository.server.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.server.repository_id}"
}

output "migrate_job_name" {
  description = "Name of the Cloud Run database migration job (null during bootstrap before Cloud Run is enabled)."
  value       = try(google_cloud_run_v2_job.migrate[0].name, null)
}

output "season_rollover_job_name" {
  description = "Name of the Cloud Run quarterly season rollover job (null during bootstrap before Cloud Run is enabled)."
  value       = try(google_cloud_run_v2_job.season_rollover[0].name, null)
}

output "scheduler_service_account_email" {
  description = "Email address of the Cloud Scheduler service account."
  value       = google_service_account.scheduler.email
}

output "jobs_service_account_email" {
  description = "Email address of the least-privilege Cloud Run Jobs service account."
  value       = google_service_account.jobs.email
}

output "load_balancer_ip" {
  description = "Static IPv4 address of the optional Global External ALB (null when enable_load_balancer is false)."
  value       = try(google_compute_global_address.lb_ip[0].address, null)
}
