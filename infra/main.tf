locals {
  service_name                 = "surrealpolitik-server"
  migrate_job_name             = "surrealpolitik-migrate"
  season_rollover_job_name     = "surrealpolitik-season-rollover"
  db_instance_name             = "surrealpolitik-pg"
  service_account_id           = "surrealpolitik-server"
  scheduler_service_account_id = "surrealpolitik-scheduler"

  common_labels = {
    app         = "surrealpolitik"
    environment = var.environment
    managed_by  = "terraform"
  }

  required_apis = toset([
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudscheduler.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
  ])
}

resource "google_project_service" "apis" {
  for_each = local.required_apis

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
