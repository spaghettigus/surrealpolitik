# Zero-cost built-in Cloud Monitoring alerts and uptime checks ($0/mo GCP free tier).
# Created automatically when Cloud Run service is enabled and `alert_email` is set.

locals {
  enable_alerts = (
    var.enable_cloud_run
    && var.enable_cloud_run_service
    && length(trimspace(var.alert_email)) > 0
  )
  uptime_host = (
    var.enable_load_balancer
    ? var.api_domain
    : try(replace(replace(google_cloud_run_v2_service.server[0].uri, "https://", ""), "/", ""), "")
  )
}

resource "google_monitoring_notification_channel" "email" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Operator Email (${var.environment})"
  type         = "email"

  labels = {
    email_address = trimspace(var.alert_email)
  }

  depends_on = [google_project_service.apis]
}

resource "google_monitoring_uptime_check_config" "live" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik /healthz/live (${var.environment})"
  timeout      = "10s"
  period       = "300s"

  http_check {
    path         = "/healthz/live"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = local.uptime_host
    }
  }

  depends_on = [google_project_service.apis, google_cloud_run_v2_service.server]
}

resource "google_monitoring_alert_policy" "uptime_failure" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Uptime Failure (${var.environment})"
  combiner     = "OR"

  conditions {
    display_name = "/healthz/live uptime check failing"

    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\" AND metric.label.check_id=\"${google_monitoring_uptime_check_config.live[0].uptime_check_id}\""
      comparison      = "COMPARISON_LT"
      threshold_value = 1
      duration        = "300s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_FRACTION_TRUE"
        cross_series_reducer = "REDUCE_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email[0].name]

  alert_strategy {
    auto_close = "1800s"
  }
}

resource "google_monitoring_alert_policy" "server_5xx" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Cloud Run 5xx Spike (${var.environment})"
  combiner     = "OR"

  conditions {
    display_name = "Cloud Run 5xx responses >= 5 in 5 minutes"

    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/request_count\" AND resource.type=\"cloud_run_revision\" AND resource.label.service_name=\"${local.service_name}\" AND metric.label.response_code_class=\"5xx\""
      comparison      = "COMPARISON_GT"
      threshold_value = 5
      duration        = "60s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email[0].name]

  alert_strategy {
    auto_close = "1800s"
  }
}

resource "google_monitoring_alert_policy" "season_rollover_failed" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Season Rollover Job Failed (${var.environment})"
  combiner     = "OR"

  conditions {
    display_name = "surrealpolitik-season-rollover execution failed"

    condition_threshold {
      filter          = "metric.type=\"run.googleapis.com/job/completed_execution_count\" AND resource.type=\"cloud_run_job\" AND resource.label.job_name=\"${local.season_rollover_job_name}\" AND metric.label.result=\"failed\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_DELTA"
        cross_series_reducer = "REDUCE_SUM"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email[0].name]

  alert_strategy {
    auto_close = "3600s"
  }
}

resource "google_monitoring_alert_policy" "cloudsql_disk_high" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Cloud SQL Disk > 80% (${var.environment})"
  combiner     = "OR"

  conditions {
    display_name = "PostgreSQL disk utilization above 80%"

    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/disk/utilization\" AND resource.type=\"cloudsql_database\" AND resource.label.database_id=\"${var.project_id}:${local.db_instance_name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.8
      duration        = "300s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email[0].name]

  alert_strategy {
    auto_close = "3600s"
  }
}

resource "google_monitoring_alert_policy" "cloudsql_connections_high" {
  count = local.enable_alerts ? 1 : 0

  project      = var.project_id
  display_name = "Surrealpolitik Cloud SQL Connections High (${var.environment})"
  combiner     = "OR"

  conditions {
    display_name = "PostgreSQL active backends >= 20"

    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/postgresql/num_backends\" AND resource.type=\"cloudsql_database\" AND resource.label.database_id=\"${var.project_id}:${local.db_instance_name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 20
      duration        = "180s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.email[0].name]

  alert_strategy {
    auto_close = "1800s"
  }
}
