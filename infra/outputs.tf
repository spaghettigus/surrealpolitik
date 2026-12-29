output "service_url" {
  description = "HTTPS URL of the Cloud Run server."
  value       = google_cloud_run_v2_service.server.uri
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
  description = "Name of the Cloud Run database migration job."
  value       = google_cloud_run_v2_job.migrate.name
}
