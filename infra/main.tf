locals {
  service_name                 = "surrealpolitik-server"
  migrate_job_name             = "surrealpolitik-migrate"
  season_rollover_job_name     = "surrealpolitik-season-rollover"
  db_instance_name             = "surrealpolitik-pg"
  service_account_id           = "surrealpolitik-server"
  jobs_service_account_id      = "surrealpolitik-jobs"
  scheduler_service_account_id = "surrealpolitik-scheduler"

  common_labels = {
    app         = "surrealpolitik"
    environment = var.environment
    managed_by  = "terraform"
  }

  base_required_apis = toset([
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudscheduler.googleapis.com",
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "monitoring.googleapis.com",
  ])

  required_apis = var.enable_load_balancer ? setunion(
    local.base_required_apis,
    toset(["compute.googleapis.com", "storage.googleapis.com"])
  ) : local.base_required_apis
}

resource "google_project_service" "apis" {
  for_each = local.required_apis

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}
