resource "google_service_account" "server" {
  account_id   = local.service_account_id
  display_name = "Surrealpolitik Cloud Run Server"

  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "server_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.server.email}"
}

resource "google_artifact_registry_repository_iam_member" "server_ar_reader" {
  project    = var.project_id
  location   = google_artifact_registry_repository.server.location
  repository = google_artifact_registry_repository.server.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.server.email}"
}

resource "google_secret_manager_secret_iam_member" "server_secret_accessor" {
  for_each = {
    db_password               = google_secret_manager_secret.db_password.secret_id
    apple_private_key         = google_secret_manager_secret.apple_private_key.secret_id
    apple_token_key           = google_secret_manager_secret.apple_token_key.secret_id
    apple_token_previous_keys = google_secret_manager_secret.apple_token_previous_keys.secret_id
    apple_root_ca_pems        = google_secret_manager_secret.apple_root_ca_pems.secret_id
    moderation_pepper         = google_secret_manager_secret.moderation_pepper.secret_id
  }

  project   = var.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.server.email}"
}

resource "google_service_account" "jobs" {
  account_id   = local.jobs_service_account_id
  display_name = "Surrealpolitik Cloud Run Jobs (Migrate & Rollover)"

  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "jobs_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.jobs.email}"
}

resource "google_artifact_registry_repository_iam_member" "jobs_ar_reader" {
  project    = var.project_id
  location   = google_artifact_registry_repository.server.location
  repository = google_artifact_registry_repository.server.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.jobs.email}"
}

# Jobs only ever need the database password and moderation pepper (for operator moderation CLI) —
# never Apple Sign-In private keys, refresh-token encryption keys, or App Store Root CAs.
resource "google_secret_manager_secret_iam_member" "jobs_db_password_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.jobs.email}"
}

resource "google_secret_manager_secret_iam_member" "jobs_moderation_pepper_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.moderation_pepper.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.jobs.email}"
}

resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  count = var.enable_cloud_run && var.enable_cloud_run_service ? 1 : 0

  project  = var.project_id
  location = google_cloud_run_v2_service.server[0].location
  name     = google_cloud_run_v2_service.server[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_service_account" "scheduler" {
  account_id   = local.scheduler_service_account_id
  display_name = "Surrealpolitik Season Rollover Scheduler"

  depends_on = [google_project_service.apis]
}

resource "google_cloud_run_v2_job_iam_member" "scheduler_invoker" {
  count = var.enable_cloud_run ? 1 : 0

  project  = var.project_id
  location = google_cloud_run_v2_job.season_rollover[0].location
  name     = google_cloud_run_v2_job.season_rollover[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler.email}"
}
