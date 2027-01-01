# Secret Manager containers only. Secret versions are populated out-of-band via
# gcloud so secret values never appear in Terraform configuration or state.

resource "google_secret_manager_secret" "db_password" {
  secret_id = "surrealpolitik-db-password"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "apple_private_key" {
  secret_id = "surrealpolitik-apple-private-key"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "apple_token_key" {
  secret_id = "surrealpolitik-apple-token-key"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "apple_token_previous_keys" {
  secret_id = "surrealpolitik-apple-token-previous-keys"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "apple_root_ca_pems" {
  secret_id = "surrealpolitik-apple-root-ca-pems"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret" "moderation_pepper" {
  secret_id = "surrealpolitik-moderation-pepper"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}
