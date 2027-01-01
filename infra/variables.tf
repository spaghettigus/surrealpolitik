variable "project_id" {
  description = "GCP project ID that hosts Surrealpolitik infrastructure."
  type        = string
}

variable "environment" {
  description = "Deployment environment label (production or staging)."
  type        = string
  default     = "production"

  validation {
    condition     = contains(["production", "staging"], var.environment)
    error_message = "environment must be either production or staging."
  }
}

variable "region" {
  description = "GCP region for Cloud Run, Cloud SQL, and Artifact Registry."
  type        = string
  default     = "us-central1"
}

variable "enable_cloud_run" {
  description = "Create the Cloud Run migration job (and the service when enable_cloud_run_service is true). Set false on initial bootstrap before secrets and the first image exist."
  type        = bool
  default     = true
}

variable "enable_cloud_run_service" {
  description = "Create the Cloud Run serving revision. Set false once after bootstrap to create and execute surrealpolitik-migrate on a fresh database before the first server boot."
  type        = bool
  default     = true
}

variable "image" {
  description = "Container image URI for the Surrealpolitik Cloud Run service. Always pin to an immutable @sha256:... digest when enable_cloud_run is true."
  type        = string
  default     = ""
}

variable "jobs_image" {
  description = "Optional container image URI override for Cloud Run jobs (migrate and season-rollover). Defaults to var.image when empty so prepare_release can advance jobs before updating the live service."
  type        = string
  default     = ""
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

variable "db_point_in_time_recovery_enabled" {
  description = "Enable 7-day continuous WAL archiving for point-in-time recovery on Cloud SQL (recommended true for production, false for staging)."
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

variable "apple_token_previous_keys_enabled" {
  description = "Mount surrealpolitik-apple-token-previous-keys as SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS during key rotation (requires a populated secret version)."
  type        = bool
  default     = false
}

variable "db_password_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-db-password."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.db_password_secret_version))
    error_message = "db_password_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "apple_private_key_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-apple-private-key."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.apple_private_key_secret_version))
    error_message = "apple_private_key_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "apple_token_key_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-apple-token-key."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.apple_token_key_secret_version))
    error_message = "apple_token_key_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "apple_token_previous_keys_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-apple-token-previous-keys."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.apple_token_previous_keys_secret_version))
    error_message = "apple_token_previous_keys_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "artifact_registry_repo_id" {
  description = "Artifact Registry Docker repository ID."
  type        = string
  default     = "surrealpolitik"
}

variable "purchases_enabled" {
  description = "Enable Election Pass StoreKit 2 purchase verification endpoints (keep false for v1.0 launch; enable on Election Day 1)."
  type        = bool
  default     = false
}

variable "allow_sandbox_iap" {
  description = "Allow Apple Sandbox IAP receipts alongside Production receipts (defaults true because Apple App Review and TestFlight validate purchases against Sandbox on the production binary; set false post-review only if explicitly rejecting Sandbox)."
  type        = bool
  default     = true
}

variable "apple_root_ca_pems_enabled" {
  description = "Mount surrealpolitik-apple-root-ca-pems as SURREALPOLITIK_APPLE_ROOT_CA_PEMS (requires a populated secret version containing Apple Root CA - G3 PEM)."
  type        = bool
  default     = false
}

variable "apple_root_ca_pems_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-apple-root-ca-pems."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.apple_root_ca_pems_secret_version))
    error_message = "apple_root_ca_pems_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "moderation_pepper_enabled" {
  description = "Mount surrealpolitik-moderation-pepper into Cloud Run (defaults true; set false only for a 1-step rollout to create the secret container on a live project before populating version 1)."
  type        = bool
  default     = true
}

variable "moderation_pepper_secret_version" {
  description = "Pinned Secret Manager version number of surrealpolitik-moderation-pepper (dedicated HMAC pepper independent of Apple refresh-token key rotation)."
  type        = string
  default     = "1"

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.moderation_pepper_secret_version))
    error_message = "moderation_pepper_secret_version must be a positive version number, not an alias such as latest."
  }
}

variable "service_deletion_protection" {
  description = "Enable Terraform and GCP deletion protection on the Cloud Run serving service (true in production, false in staging)."
  type        = bool
  default     = true
}

variable "share_base_url" {
  description = "Base HTTPS URL used for Friend Challenge Universal Links (e.g. https://api.surrealpolitik.surrealdente.com)."
  type        = string
  default     = "https://api.surrealpolitik.surrealdente.com"

  validation {
    condition     = startswith(var.share_base_url, "https://")
    error_message = "share_base_url must begin with https://."
  }
}

variable "alert_email" {
  description = "Optional operator email address for $0/mo built-in Cloud Monitoring alerts and uptime checks. Leave empty to skip alert resources."
  type        = string
  default     = ""
  sensitive   = true
}

variable "enable_load_balancer" {
  description = "Provision an optional Global External Application Load Balancer + Cloud Armor + GCS CDN (+~$24/mo). Leave false for the ~$10/mo direct Cloud Run launch stack."
  type        = bool
  default     = false
}

variable "api_domain" {
  description = "API custom domain fronted by the optional Global External ALB."
  type        = string
  default     = "api.surrealpolitik.surrealdente.com"
}

variable "web_domain" {
  description = "Optional static web domain served via GCS CDN when enable_load_balancer is true."
  type        = string
  default     = "surrealpolitik.surrealdente.com"
}

variable "trusted_proxy_hops" {
  description = "Trusted reverse proxy hops for X-Forwarded-For client IP extraction (1 on direct Cloud Run; automatically >= 2 when enable_load_balancer is true)."
  type        = number
  default     = 1

  validation {
    condition     = var.trusted_proxy_hops >= 1 && var.trusted_proxy_hops <= 4 && floor(var.trusted_proxy_hops) == var.trusted_proxy_hops
    error_message = "trusted_proxy_hops must be an integer between 1 and 4."
  }
}
