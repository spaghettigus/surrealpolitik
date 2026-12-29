resource "google_artifact_registry_repository" "server" {
  location               = var.region
  repository_id          = var.artifact_registry_repo_id
  description            = "Container images for the Surrealpolitik server."
  format                 = "DOCKER"
  labels                 = local.common_labels
  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-cache-tags"
    action = "KEEP"

    condition {
      tag_state    = "TAGGED"
      tag_prefixes = ["build", "runtime"]
    }
  }

  cleanup_policies {
    id     = "keep-recent-versions"
    action = "KEEP"

    most_recent_versions {
      keep_count = 10
    }
  }

  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"

    condition {
      tag_state  = "UNTAGGED"
      older_than = "604800s"
    }
  }

  cleanup_policies {
    id     = "delete-old-versions"
    action = "DELETE"

    condition {
      tag_state  = "ANY"
      older_than = "1209600s"
    }
  }

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.apis["artifactregistry.googleapis.com"]]
}
