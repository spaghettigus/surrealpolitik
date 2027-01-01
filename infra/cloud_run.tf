locals {
  jobs_image = length(trimspace(var.jobs_image)) > 0 ? var.jobs_image : var.image
}

resource "google_cloud_run_v2_service" "server" {
  count = var.enable_cloud_run && var.enable_cloud_run_service ? 1 : 0

  name                = local.service_name
  location            = var.region
  ingress             = var.enable_load_balancer ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.service_deletion_protection
  labels              = local.common_labels

  lifecycle {
    precondition {
      condition     = length(trimspace(var.image)) > 0
      error_message = "image must be set to a non-empty container image reference when enable_cloud_run is true."
    }

    precondition {
      condition     = !var.purchases_enabled || var.apple_root_ca_pems_enabled
      error_message = "apple_root_ca_pems_enabled must be true (with surrealpolitik-apple-root-ca-pems populated) whenever purchases_enabled is true."
    }
  }

  template {
    service_account                  = google_service_account.server.email
    execution_environment            = "EXECUTION_ENVIRONMENT_GEN2"
    timeout                          = "3600s"
    max_instance_request_concurrency = 1000

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = 1
    }

    volumes {
      name = "cloudsql"

      cloud_sql_instance {
        instances = [google_sql_database_instance.postgres.connection_name]
      }
    }

    containers {
      image = var.image

      # Leave port name unset so Cloud Run uses HTTP/1.1 end-to-end (required for WebSockets).
      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }

        cpu_idle          = true
        startup_cpu_boost = true
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      env {
        name  = "SURREALPOLITIK_DB_SOCKET_PATH"
        value = "/cloudsql/${google_sql_database_instance.postgres.connection_name}/.s.PGSQL.5432"
      }

      env {
        name  = "SURREALPOLITIK_DB_USER"
        value = var.db_user
      }

      env {
        name  = "SURREALPOLITIK_DB_NAME"
        value = var.db_name
      }

      env {
        name  = "SURREALPOLITIK_DB_POOL_SIZE"
        value = tostring(var.db_pool_size)
      }

      env {
        name  = "SURREALPOLITIK_APPLE_TEAM_ID"
        value = var.apple_team_id
      }

      env {
        name  = "SURREALPOLITIK_APPLE_KEY_ID"
        value = var.apple_key_id
      }

      env {
        name  = "SURREALPOLITIK_APPLE_TOKEN_KEY_VERSION"
        value = var.apple_token_key_version
      }

      env {
        name = "SURREALPOLITIK_DB_PASSWORD"

        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = var.db_password_secret_version
          }
        }
      }

      env {
        name = "SURREALPOLITIK_APPLE_PRIVATE_KEY"

        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.apple_private_key.secret_id
            version = var.apple_private_key_secret_version
          }
        }
      }

      env {
        name = "SURREALPOLITIK_APPLE_TOKEN_KEY"

        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.apple_token_key.secret_id
            version = var.apple_token_key_secret_version
          }
        }
      }

      dynamic "env" {
        for_each = var.moderation_pepper_enabled ? [1] : []
        content {
          name = "SURREALPOLITIK_MODERATION_PEPPER"

          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.moderation_pepper.secret_id
              version = var.moderation_pepper_secret_version
            }
          }
        }
      }

      dynamic "env" {
        for_each = var.apple_token_previous_keys_enabled ? [1] : []

        content {
          name = "SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS"

          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.apple_token_previous_keys.secret_id
              version = var.apple_token_previous_keys_secret_version
            }
          }
        }
      }

      env {
        name  = "SURREALPOLITIK_PURCHASES_ENABLED"
        value = var.purchases_enabled ? "1" : "0"
      }

      env {
        name  = "SURREALPOLITIK_ALLOW_SANDBOX_IAP"
        value = var.allow_sandbox_iap ? "1" : "0"
      }

      env {
        name  = "SURREALPOLITIK_SHARE_BASE_URL"
        value = var.share_base_url
      }

      env {
        name  = "SURREALPOLITIK_TRUSTED_PROXY_HOPS"
        value = tostring(var.enable_load_balancer ? max(2, var.trusted_proxy_hops) : var.trusted_proxy_hops)
      }

      env {
        name  = "SURREALPOLITIK_TRUST_LB_CLIENT_IP_HEADER"
        value = var.enable_load_balancer ? "1" : "0"
      }

      dynamic "env" {
        for_each = var.apple_root_ca_pems_enabled ? [1] : []

        content {
          name = "SURREALPOLITIK_APPLE_ROOT_CA_PEMS"

          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.apple_root_ca_pems.secret_id
              version = var.apple_root_ca_pems_secret_version
            }
          }
        }
      }

      startup_probe {
        http_get {
          path = "/healthz/startup"
          port = 8080
        }
        initial_delay_seconds = 1
        period_seconds        = 3
        timeout_seconds       = 3
        failure_threshold     = 20
      }

      liveness_probe {
        http_get {
          path = "/healthz/live"
          port = 8080
        }
        period_seconds    = 30
        timeout_seconds   = 5
        failure_threshold = 3
      }
    }
  }

  depends_on = [
    google_project_service.apis,
    google_project_iam_member.server_cloudsql_client,
    google_artifact_registry_repository_iam_member.server_ar_reader,
    google_secret_manager_secret_iam_member.server_secret_accessor,
    google_sql_database.app,
  ]
}

resource "google_cloud_run_v2_job" "migrate" {
  count = var.enable_cloud_run ? 1 : 0

  name                = local.migrate_job_name
  location            = var.region
  deletion_protection = false
  labels              = local.common_labels

  lifecycle {
    precondition {
      condition     = length(trimspace(local.jobs_image)) > 0
      error_message = "image or jobs_image must be set to a non-empty container image reference when enable_cloud_run is true."
    }
  }

  template {
    parallelism = 1
    task_count  = 1

    template {
      service_account       = google_service_account.jobs.email
      execution_environment = "EXECUTION_ENVIRONMENT_GEN2"
      timeout               = "300s"
      max_retries           = 0

      volumes {
        name = "cloudsql"

        cloud_sql_instance {
          instances = [google_sql_database_instance.postgres.connection_name]
        }
      }

      containers {
        image = local.jobs_image
        args  = ["migrate", "--env", "production", "--yes"]

        resources {
          limits = {
            cpu    = "1"
            memory = "512Mi"
          }
        }

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }

        env {
          name  = "SURREALPOLITIK_DB_SOCKET_PATH"
          value = "/cloudsql/${google_sql_database_instance.postgres.connection_name}/.s.PGSQL.5432"
        }

        env {
          name  = "SURREALPOLITIK_DB_USER"
          value = var.db_user
        }

        env {
          name  = "SURREALPOLITIK_DB_NAME"
          value = var.db_name
        }

        env {
          name  = "SURREALPOLITIK_DB_POOL_SIZE"
          value = "2"
        }

        env {
          name = "SURREALPOLITIK_DB_PASSWORD"

          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.db_password.secret_id
              version = var.db_password_secret_version
            }
          }
        }

        dynamic "env" {
          for_each = var.moderation_pepper_enabled ? [1] : []
          content {
            name = "SURREALPOLITIK_MODERATION_PEPPER"

            value_source {
              secret_key_ref {
                secret  = google_secret_manager_secret.moderation_pepper.secret_id
                version = var.moderation_pepper_secret_version
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    google_project_service.apis,
    google_project_iam_member.jobs_cloudsql_client,
    google_artifact_registry_repository_iam_member.jobs_ar_reader,
    google_secret_manager_secret_iam_member.jobs_db_password_accessor,
    google_secret_manager_secret_iam_member.jobs_moderation_pepper_accessor,
    google_sql_database.app,
  ]
}

resource "google_cloud_run_v2_job" "season_rollover" {
  count = var.enable_cloud_run ? 1 : 0

  name                = local.season_rollover_job_name
  location            = var.region
  deletion_protection = false
  labels              = local.common_labels

  lifecycle {
    precondition {
      condition     = length(trimspace(local.jobs_image)) > 0
      error_message = "image or jobs_image must be set to a non-empty container image reference when enable_cloud_run is true."
    }
  }

  template {
    parallelism = 1
    task_count  = 1

    template {
      service_account       = google_service_account.jobs.email
      execution_environment = "EXECUTION_ENVIRONMENT_GEN2"
      timeout               = "1200s"
      max_retries           = 3

      volumes {
        name = "cloudsql"

        cloud_sql_instance {
          instances = [google_sql_database_instance.postgres.connection_name]
        }
      }

      containers {
        image = local.jobs_image
        args  = ["season-rollover", "--env", "production"]

        resources {
          limits = {
            cpu    = "1"
            memory = "512Mi"
          }
        }

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }

        env {
          name  = "SURREALPOLITIK_DB_SOCKET_PATH"
          value = "/cloudsql/${google_sql_database_instance.postgres.connection_name}/.s.PGSQL.5432"
        }

        env {
          name  = "SURREALPOLITIK_DB_USER"
          value = var.db_user
        }

        env {
          name  = "SURREALPOLITIK_DB_NAME"
          value = var.db_name
        }

        env {
          name  = "SURREALPOLITIK_DB_POOL_SIZE"
          value = "2"
        }

        env {
          name = "SURREALPOLITIK_DB_PASSWORD"

          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.db_password.secret_id
              version = var.db_password_secret_version
            }
          }
        }

        dynamic "env" {
          for_each = var.moderation_pepper_enabled ? [1] : []

          content {
            name = "SURREALPOLITIK_MODERATION_PEPPER"

            value_source {
              secret_key_ref {
                secret  = google_secret_manager_secret.moderation_pepper.secret_id
                version = var.moderation_pepper_secret_version
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    google_project_service.apis,
    google_project_iam_member.jobs_cloudsql_client,
    google_artifact_registry_repository_iam_member.jobs_ar_reader,
    google_secret_manager_secret_iam_member.jobs_db_password_accessor,
    google_secret_manager_secret_iam_member.jobs_moderation_pepper_accessor,
    google_sql_database.app,
  ]
}
