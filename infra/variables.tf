variable "project_id" {
  description = "GCP project ID that hosts Surrealpolitik infrastructure."
  type        = string
}

variable "region" {
  description = "GCP region for Cloud Run, Cloud SQL, and Artifact Registry."
  type        = string
  default     = "us-central1"
}

variable "image" {
  description = "Container image URI for the Surrealpolitik server. Always pin to an immutable @sha256:... digest."
  type        = string

  validation {
    condition     = length(trimspace(var.image)) > 0
    error_message = "image must be a non-empty container image reference (prefer an immutable @sha256:... digest)."
  }
}

variable "min_instances" {
  description = "Minimum Cloud Run instances (0 scales to zero; 1 keeps a warm instance to avoid cold starts)."
  type        = number
  default     = 0

  validation {
    condition     = var.min_instances == 0 || var.min_instances == 1
    error_message = "min_instances must be 0 or 1."
  }
}

variable "db_tier" {
  description = "Cloud SQL machine tier."
  type        = string
  default     = "db-f1-micro"
}

variable "db_name" {
  description = "PostgreSQL database name."
  type        = string
  default     = "surrealpolitik"
}

variable "db_user" {
  description = "PostgreSQL application user name (created out-of-band via gcloud so the password never enters Terraform state)."
  type        = string
  default     = "surrealpolitik"
}

variable "db_deletion_protection" {
  description = "Enable Terraform and GCP deletion protection on the Cloud SQL instance."
  type        = bool
  default     = true
}

variable "db_pool_size" {
  description = "PostgreSQL connection pool size per event loop. Keep at 1-8 for db-f1-micro (~25 max_connections including LISTEN and deploy overlap)."
  type        = number
  default     = 4

  validation {
    condition     = var.db_pool_size >= 1 && var.db_pool_size <= 8 && floor(var.db_pool_size) == var.db_pool_size
    error_message = "db_pool_size must be an integer between 1 and 8."
  }
}

variable "apple_bundle_id" {
  description = "iOS app bundle identifier used for Sign in with Apple."
  type        = string
  default     = "com.surrealdente.surrealpolitik"
}

variable "apple_team_id" {
  description = "10-character Apple Developer Team ID."
  type        = string

  validation {
    condition     = can(regex("^[A-Z0-9]{10}$", var.apple_team_id))
    error_message = "apple_team_id must be a 10-character uppercase alphanumeric Apple Team ID."
  }
}

variable "apple_key_id" {
  description = "10-character Sign in with Apple Key ID."
  type        = string

  validation {
    condition     = can(regex("^[A-Z0-9]{10}$", var.apple_key_id))
    error_message = "apple_key_id must be a 10-character uppercase alphanumeric Apple Key ID."
  }
}

variable "apple_token_key_version" {
  description = "Active AES-256-GCM key version for encrypting stored Apple refresh tokens."
  type        = string
  default     = "1"
}

variable "artifact_registry_repo_id" {
  description = "Artifact Registry Docker repository ID."
  type        = string
  default     = "surrealpolitik"
}
