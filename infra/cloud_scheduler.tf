resource "google_cloud_scheduler_job" "season_rollover" {
  count = var.enable_cloud_run && var.enable_cloud_run_service ? 1 : 0

  name             = "surrealpolitik-season-rollover"
  region           = var.region
  description      = "Triggers quarterly UTC season rollover (Hall of Fame snapshot, badges, and Elo compression)."
  schedule         = "5 0 1 1,4,7,10 *"
  time_zone        = "Etc/UTC"
  attempt_deadline = "320s"

  retry_config {
    retry_count = 3
  }

  http_target {
    http_method = "POST"
    uri         = "https://run.googleapis.com/v2/projects/${var.project_id}/locations/${var.region}/jobs/${google_cloud_run_v2_job.season_rollover[0].name}:run"

    oauth_token {
      service_account_email = google_service_account.scheduler.email
      scope                 = "https://www.googleapis.com/auth/cloud-platform"
    }
  }

  depends_on = [
    google_project_service.apis,
    google_cloud_run_v2_job_iam_member.scheduler_invoker,
  ]
}
