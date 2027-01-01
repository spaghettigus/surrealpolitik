# Optional Global External Application Load Balancer + Cloud Armor WAF + GCS Static CDN.
# Disabled by default (`enable_load_balancer = false`) to keep launch spend at ~$10/mo.
# Flip `enable_load_balancer = true` when live traffic justifies Cloud Armor & CDN (+~$24/mo).

locals {
  enable_lb = (
    var.enable_load_balancer
    && var.enable_cloud_run
    && var.enable_cloud_run_service
  )
}

resource "google_compute_global_address" "lb_ip" {
  count = local.enable_lb ? 1 : 0

  project    = var.project_id
  name       = "surrealpolitik-lb-ip"
  depends_on = [google_project_service.apis]
}

resource "google_compute_region_network_endpoint_group" "cloud_run_neg" {
  count = local.enable_lb ? 1 : 0

  project               = var.project_id
  name                  = "surrealpolitik-server-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = google_cloud_run_v2_service.server[0].name
  }
}

resource "google_compute_security_policy" "waf" {
  count = local.enable_lb ? 1 : 0

  project     = var.project_id
  name        = "surrealpolitik-cloud-armor"
  description = "Per-IP rate limiting and edge protection for Surrealpolitik API & WebSockets."

  rule {
    action   = "throttle"
    priority = 1000

    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }

    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"

      rate_limit_threshold {
        count        = 300
        interval_sec = 60
      }
    }
  }

  rule {
    action   = "allow"
    priority = 2147483647

    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_compute_backend_service" "api" {
  count = local.enable_lb ? 1 : 0

  project               = var.project_id
  name                  = "surrealpolitik-api-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTP"
  # Omit `timeout_sec`: GCP serverless NEG backends reject it and inherit Cloud Run's 3600s timeout.
  security_policy = google_compute_security_policy.waf[0].id

  custom_request_headers = [
    "X-Surreal-Client-IP:{client_ip}",
  ]

  backend {
    group = google_compute_region_network_endpoint_group.cloud_run_neg[0].id
  }
}

resource "google_storage_bucket" "site" {
  count = local.enable_lb ? 1 : 0

  project                     = var.project_id
  name                        = "${var.project_id}-site"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = var.environment != "production"
  labels                      = local.common_labels

  website {
    main_page_suffix = "index.html"
    not_found_page   = "404.html"
  }

  depends_on = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "site_public_read" {
  count = local.enable_lb ? 1 : 0

  bucket = google_storage_bucket.site[0].name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

resource "google_compute_backend_bucket" "site" {
  count = local.enable_lb ? 1 : 0

  project     = var.project_id
  name        = "surrealpolitik-site-backend"
  bucket_name = google_storage_bucket.site[0].name
  enable_cdn  = true
}

resource "google_compute_url_map" "https" {
  count = local.enable_lb ? 1 : 0

  project         = var.project_id
  name            = "surrealpolitik-https-map"
  default_service = google_compute_backend_service.api[0].id

  host_rule {
    hosts        = [var.api_domain]
    path_matcher = "api"
  }

  host_rule {
    hosts        = [var.web_domain]
    path_matcher = "web"
  }

  path_matcher {
    name            = "api"
    default_service = google_compute_backend_service.api[0].id
  }

  path_matcher {
    name            = "web"
    default_service = google_compute_backend_bucket.site[0].id

    path_rule {
      paths   = ["/c/*", "/.well-known/apple-app-site-association"]
      service = google_compute_backend_service.api[0].id
    }
  }
}

resource "google_compute_managed_ssl_certificate" "lb_cert" {
  count = local.enable_lb ? 1 : 0

  project = var.project_id
  name    = "surrealpolitik-managed-cert"

  managed {
    domains = [var.api_domain, var.web_domain]
  }
}

resource "google_compute_target_https_proxy" "https" {
  count = local.enable_lb ? 1 : 0

  project          = var.project_id
  name             = "surrealpolitik-https-proxy"
  url_map          = google_compute_url_map.https[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.lb_cert[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count = local.enable_lb ? 1 : 0

  project               = var.project_id
  name                  = "surrealpolitik-https-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_protocol           = "TCP"
  port_range            = "443"
  ip_address            = google_compute_global_address.lb_ip[0].address
  target                = google_compute_target_https_proxy.https[0].id
}
