resource "google_sql_database_instance" "postgres" {
  name                = local.db_instance_name
  region              = var.region
  database_version    = "POSTGRES_17"
  edition             = "ENTERPRISE"
  deletion_protection = var.db_deletion_protection

  settings {
    tier                        = var.db_tier
    availability_type           = "ZONAL"
    deletion_protection_enabled = var.db_deletion_protection
    disk_type                   = "PD_SSD"
    disk_size                   = 10
    disk_autoresize             = true
    disk_autoresize_limit       = 20
    user_labels                 = local.common_labels

    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = false

      backup_retention_settings {
        retained_backups = 7
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = 7
      hour         = 8
      update_track = "stable"
    }
  }

  depends_on = [google_project_service.apis["sqladmin.googleapis.com"]]
}

resource "google_sql_database" "app" {
  name     = var.db_name
  instance = google_sql_database_instance.postgres.name
}
