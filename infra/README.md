# Surrealpolitik Infrastructure (`infra/`)

Terraform configuration for running the Surrealpolitik match server on Google Cloud Run (Gen2) with Cloud SQL for PostgreSQL 17, Artifact Registry, and Secret Manager.

Secret values never enter Terraform configuration or state. Terraform creates only the Secret Manager containers; the owner populates secret versions and the PostgreSQL user directly with `gcloud`.

## 1. Monthly cost estimates and billing alerts

Single-instance Cloud Run (`max_instance_count = 1`, 1 vCPU, 512 MiB, `cpu_idle = true`) plus zonal `db-f1-micro` PostgreSQL 17 with 10 GB PD-SSD and Cloud SQL Unix domain socket (no VPC connector).

| Traffic profile | Estimated monthly cost (USD) | Notes |
|---|---|---|
| Low traffic / Internal TestFlight (`min_instances = 0`) | ~$10 | Mostly Cloud SQL (`db-f1-micro` + 10 GB SSD); Cloud Run stays largely inside free tier |
| ~100 DAU (`min_instances = 0`) | ~$26 | Active WebSocket hours plus Cloud SQL and light egress |
| Hard ceiling (1 instance busy 24/7) | ~$71 to $76 | `max_instance_count = 1` caps Cloud Run compute spend |
| Optional warm instance (`min_instances = 1`) | +$9.86 | Eliminates cold starts on idle periods |

Set two GCP Billing Budget alerts immediately after creating the project:

1. In Google Cloud Console, open **Billing > Budgets & alerts > Create budget**.
2. Create a monthly budget at **$25** (alerts at 50%, 90%, 100%) and a second budget at **$50** (alerts at 50%, 90%, 100%).
3. Confirm email notifications are enabled for the billing administrator account.

## 2. One-time GCP bootstrap

Export shell variables for your new GCP project (replace placeholders with your values):

```bash
export PROJECT_ID="your-gcp-project-id"
export REGION="us-central1"
export TFSTATE_BUCKET="${PROJECT_ID}-tfstate"
export GITHUB_REPO="spaghettigus/surrealpolitik"
```

### 2.1 Project, APIs, and remote state bucket

```bash
gcloud config set project "$PROJECT_ID"

gcloud services enable \
  run.googleapis.com \
  sqladmin.googleapis.com \
  secretmanager.googleapis.com \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  cloudresourcemanager.googleapis.com

gcloud storage buckets create "gs://${TFSTATE_BUCKET}" \
  --location="$REGION" \
  --uniform-bucket-level-access \
  --public-access-prevention

gcloud storage buckets update "gs://${TFSTATE_BUCKET}" --versioning
```

### 2.2 Workload Identity Federation for GitHub Actions

Create a dedicated Terraform runner service account and bind GitHub Actions OIDC to it so CI authenticates without long-lived JSON keys:

```bash
export PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
export TF_RUNNER_SA="surrealpolitik-tf-runner@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud iam service-accounts create surrealpolitik-tf-runner \
  --display-name="Surrealpolitik Terraform Runner"

for role in \
  roles/run.admin \
  roles/cloudsql.admin \
  roles/secretmanager.admin \
  roles/artifactregistry.admin \
  roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountUser \
  roles/resourcemanager.projectIamAdmin \
  roles/serviceusage.serviceUsageAdmin; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${TF_RUNNER_SA}" \
    --role="$role"
done

gcloud storage buckets add-iam-policy-binding "gs://${TFSTATE_BUCKET}" \
  --member="serviceAccount:${TF_RUNNER_SA}" \
  --role="roles/storage.objectAdmin"

gcloud iam workload-identity-pools create github-pool \
  --location="global" \
  --display-name="GitHub Actions Pool"

gcloud iam workload-identity-pools providers create-oidc github-provider \
  --location="global" \
  --workload-identity-pool="github-pool" \
  --display-name="GitHub Actions Provider" \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.environment=assertion.environment" \
  --attribute-condition="assertion.repository == '${GITHUB_REPO}' && assertion.environment == 'production'"

gcloud iam service-accounts add-iam-policy-binding "$TF_RUNNER_SA" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/attribute.repository/${GITHUB_REPO}"
```

Save the Workload Identity Provider resource name for GitHub Environment setup:

```text
projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider
```

### 2.3 First Artifact Registry image build

Create the Artifact Registry repository once (or import it into Terraform if created ahead of the first apply) and build the first immutable server image digest via `Server/cloudbuild.yaml`:

```bash
gcloud artifacts repositories create surrealpolitik \
  --repository-format=docker \
  --location="$REGION" \
  --description="Container images for the Surrealpolitik server."

gcloud builds submit . \
  --config=Server/cloudbuild.yaml \
  --substitutions="_REGION=${REGION},_REPO=surrealpolitik"
```

If you created the repository manually before the first Terraform run, import it before applying:

```bash
terraform -chdir=infra init \
  -backend-config="bucket=${TFSTATE_BUCKET}" \
  -backend-config="prefix=surrealpolitik/terraform/state"

terraform -chdir=infra import \
  google_artifact_registry_repository.server \
  "projects/${PROJECT_ID}/locations/${REGION}/repositories/surrealpolitik"
```

Record the resulting immutable digest:

```bash
gcloud artifacts docker images list \
  "${REGION}-docker.pkg.dev/${PROJECT_ID}/surrealpolitik/server" \
  --include-tags --sort-by="~UPDATE_TIME" --limit=5
```

## 3. Cloud SQL user and Secret Manager versions

Run these commands after the first Terraform apply creates the Cloud SQL instance (`surrealpolitik-pg`) and the three Secret Manager containers. None of these commands echo secret values to stdout.

### 3.1 Generate DB password, create Postgres user, and store secret

```bash
umask 077
TMP_DB_PASS="$(mktemp)"
trap 'rm -f "$TMP_DB_PASS"' EXIT

openssl rand -base64 32 | tr -d '\n' > "$TMP_DB_PASS"

gcloud secrets versions add surrealpolitik-db-password \
  --data-file="$TMP_DB_PASS"

gcloud sql users create surrealpolitik \
  --instance=surrealpolitik-pg \
  --password="$(cat "$TMP_DB_PASS")"

rm -f "$TMP_DB_PASS"
```

### 3.2 Generate 32-byte base64 AES-256-GCM token encryption key

```bash
openssl rand -base64 32 | tr -d '\n' | \
  gcloud secrets versions add surrealpolitik-apple-token-key --data-file=-
```

### 3.3 Upload the Sign in with Apple `.p8` private key

```bash
gcloud secrets versions add surrealpolitik-apple-private-key \
  --data-file="/path/to/AuthKey_YOURKEYID0.p8"
```

Verify that all three secrets have an enabled latest version (this prints metadata only, never values):

```bash
for s in surrealpolitik-db-password surrealpolitik-apple-token-key surrealpolitik-apple-private-key; do
  gcloud secrets versions list "$s" --limit=1
done
```

## 4. GitHub Environment (`production`) configuration

In GitHub, open **Settings > Environments**, create an environment named `production` (optionally adding required reviewers), and set the following:

### Secrets
- `GCP_WIF_PROVIDER`: `projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider`
- `GCP_SERVICE_ACCOUNT`: `surrealpolitik-tf-runner@<PROJECT_ID>.iam.gserviceaccount.com`
- `GCP_TFSTATE_BUCKET`: `<PROJECT_ID>-tfstate`
- `GCP_PROJECT_ID`: `<PROJECT_ID>`
- `APPLE_TEAM_ID`: 10-character Apple Developer Team ID
- `APPLE_KEY_ID`: 10-character Sign in with Apple Key ID

### Variables
- `GCP_REGION`: `us-central1`
- `SERVER_IMAGE`: `<REGION>-docker.pkg.dev/<PROJECT_ID>/surrealpolitik/server@sha256:<digest>`
- `MIN_INSTANCES`: `0` (set to `1` if you want a warm instance)

## 5. Standard release and deploy sequence

1. **Build and push an immutable server image digest:**
   ```bash
   gcloud builds submit . \
     --config=Server/cloudbuild.yaml \
     --substitutions="_REGION=${REGION},_REPO=surrealpolitik"
   ```
2. **Run a dry-run Terraform plan:** In GitHub Actions, run **Deploy Infrastructure** with `plan_only = true` and `image` set to the new `@sha256:...` digest.
3. **Review the plan output:** Confirm the expected resource diff and confirm zero secret values appear in the plan.
4. **Update and run database migrations before serving the new image:**
   If the release adds schema migrations, apply or update the job image first, then execute:
   ```bash
   gcloud run jobs execute surrealpolitik-migrate --region="$REGION" --wait
   ```
5. **Apply the infrastructure change:** Run **Deploy Infrastructure** with `plan_only = false` and the same `@sha256:...` digest. Update the `SERVER_IMAGE` environment variable to that digest once verified.

## 6. Apple Developer and Internal TestFlight checklist

1. **App ID:** In Apple Developer Portal, verify `com.surrealdente.surrealpolitik` has the **Sign in with Apple** capability enabled (Primary App ID).
2. **Sign in with Apple Key:** Create a key with Sign in with Apple enabled, download the `.p8` file once, upload it to `surrealpolitik-apple-private-key` (section 3.3), and record the 10-character Key ID.
3. **Server-to-Server notification URL:** In the App ID's Sign in with Apple configuration, set the endpoint URL to:
   ```text
   https://<service-url-host>/v1/apple/notifications
   ```
   Use the `service_url` output from Terraform (`*.run.app` for Internal TestFlight).
4. **Local Xcode config:** Create the gitignored file `App/Config/Local.xcconfig` with your Team ID and deployed server URL (note `/$()/` escapes `//` so Xcode does not treat it as an xcconfig comment):
   ```xcconfig
   DEVELOPMENT_TEAM = YOURTEAMID
   SURREALPOLITIK_SERVER_URL = https:/$()/<service-url-host>
   ```
5. **Archive and upload:** In Xcode, select **Any iOS Device (arm64)**, run **Product > Archive**, and distribute to **App Store Connect > TestFlight** for Internal Testing.

## 7. Gate 7 verification checklist

Use the default Cloud Run `*.run.app` URL first (custom domain mapping is deferred to Phase 9):

- [ ] `GET https://<service-url-host>/healthz/live` returns `200`.
- [ ] `GET https://<service-url-host>/healthz/ready` returns `200` (confirms Postgres connectivity over `/cloudsql`).
- [ ] `gcloud run jobs execute surrealpolitik-migrate --region="$REGION" --wait` completes with exit code 0.
- [ ] `POST https://<service-url-host>/v1/auth/test-signin-local` returns `404` (confirms Release binary stripped local test sign-in).
- [ ] Internal TestFlight build signs in with Apple on a physical device, claims a stage name, accepts consent, and completes a live online match over `wss://<service-url-host>/v1/ws`.
- [ ] In-app account deletion completes cleanly (`204`) and revokes the Apple refresh token.
- [ ] GCP Billing Budget alerts ($25 and $50) are active.
