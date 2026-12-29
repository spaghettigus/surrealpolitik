# Partial GCS backend configuration. Supply bucket and prefix at init time:
#   terraform init \
#     -backend-config="bucket=<tfstate-bucket>" \
#     -backend-config="prefix=surrealpolitik/terraform/state"
terraform {
  backend "gcs" {}
}
