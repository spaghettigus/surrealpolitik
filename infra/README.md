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
  cloudscheduler.googleapis.com \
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

Create a dedicated Terraform runner service account and bind GitHub Actions OIDC to it so CI authenticates without long-lived JSON keys. Use `roles/iam.serviceAccountCreator` (instead of `serviceAccountAdmin`) so the runner cannot modify IAM policies on other service accounts, use a custom secrets-metadata role (without `secretmanager.versions.access`, noting the runner still manages secret IAM bindings and Cloud Run revisions), and restrict WIF OIDC tokens to `main` and the `production` environment:

```bash
export PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
export TF_RUNNER_SA="surrealpolitik-tf-runner@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud iam service-accounts create surrealpolitik-tf-runner \
  --display-name="Surrealpolitik Terraform Runner"

gcloud iam roles create surrealpolitikSecretContainerAdmin \
  --project="$PROJECT_ID" \
  --title="Surrealpolitik Secret Container Admin" \
  --description="Manage Secret Manager containers and IAM without direct secret version read permissions" \
  --permissions="secretmanager.secrets.create,secretmanager.secrets.delete,secretmanager.secrets.get,secretmanager.secrets.list,secretmanager.secrets.update,secretmanager.secrets.getIamPolicy,secretmanager.secrets.setIamPolicy"

for role in \
  roles/run.admin \
  roles/cloudsql.admin \
  "projects/${PROJECT_ID}/roles/surrealpolitikSecretContainerAdmin" \
  roles/artifactregistry.admin \
  roles/cloudscheduler.admin \
  roles/iam.serviceAccountCreator \
  roles/serviceusage.serviceUsageAdmin; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${TF_RUNNER_SA}" \
    --role="$role"
done

# Grant projectIamAdmin conditionally so the runner can only bind roles/cloudsql.client.
# Note ^:^ changes gcloud's key-value delimiter so the comma inside hasOnly(...) is preserved.
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:${TF_RUNNER_SA}" \
  --role="roles/resourcemanager.projectIamAdmin" \
  --condition="^:^title=cloudsql-client-only:expression=api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(['roles/cloudsql.client'])"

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
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref,attribute.environment=assertion.environment" \
  --attribute-condition="assertion.repository == '${GITHUB_REPO}' && assertion.ref == 'refs/heads/main' && assertion.environment == 'production'"

gcloud iam service-accounts add-iam-policy-binding "$TF_RUNNER_SA" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/attribute.repository/${GITHUB_REPO}"
```

Save the Workload Identity Provider resource name for GitHub Environment setup:

```text
projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider
```

### 2.3 Configure GitHub Environment (`production`) and run bootstrap apply

Configure the GitHub `production` environment first (section 4, restricting deployment branches to `main` only), then run **Deploy Infrastructure** from GitHub Actions with `deploy_stage = bootstrap` and `plan_only = true` to inspect the bootstrap plan. Re-run with `deploy_stage = bootstrap` and `plan_only = false`.

Bootstrap creates the Artifact Registry repository, Cloud SQL instance and database, Secret Manager containers, and the runtime service account without creating Cloud Run yet (so no local Terraform install or manual `terraform import` is needed). The workflow refuses `deploy_stage = bootstrap` or `migrate_job` if the plan would delete any existing resource.

After bootstrap creates `surrealpolitik-server@${PROJECT_ID}.iam.gserviceaccount.com` and `surrealpolitik-scheduler@${PROJECT_ID}.iam.gserviceaccount.com`, grant `roles/iam.serviceAccountUser` on those two accounts (not project-wide) so the runner can deploy Cloud Run revisions and the Cloud Scheduler job using them:

```bash
gcloud iam service-accounts add-iam-policy-binding \
  "surrealpolitik-server@${PROJECT_ID}.iam.gserviceaccount.com" \
  --role="roles/iam.serviceAccountUser" \
  --member="serviceAccount:${TF_RUNNER_SA}"

gcloud iam service-accounts add-iam-policy-binding \
  "surrealpolitik-scheduler@${PROJECT_ID}.iam.gserviceaccount.com" \
  --role="roles/iam.serviceAccountUser" \
  --member="serviceAccount:${TF_RUNNER_SA}"
```

### 2.4 Build and push the first server image

Submit the first release container build to Cloud Build using `Server/cloudbuild.yaml` (pass `COMMIT_SHA` explicitly because manual `gcloud builds submit` leaves it unset):

```bash
export IMAGE_REPO="${REGION}-docker.pkg.dev/${PROJECT_ID}/surrealpolitik"

gcloud builds submit . \
  --config=Server/cloudbuild.yaml \
  --substitutions="_IMAGE=${IMAGE_REPO}/server,_CACHE=${IMAGE_REPO}/server-cache,COMMIT_SHA=$(git rev-parse HEAD)"
```

Record the resulting immutable `@sha256:...` digest and save it as the `SERVER_IMAGE` variable in the GitHub `production` environment:

```bash
gcloud artifacts docker images list \
  "${IMAGE_REPO}/server" \
  --include-tags --sort-by="~UPDATE_TIME" --limit=5
```

## 3. Cloud SQL user and Secret Manager versions

Run these commands after the bootstrap Terraform apply (section 2.3) creates the Cloud SQL instance (`surrealpolitik-pg`) and the Secret Manager containers, and before enabling Cloud Run. None of these commands echo secret values to stdout.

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

In GitHub, open **Settings > Environments**, create an environment named `production`, restrict **Deployment branches and tags** to `main` only (optionally adding required reviewers), and set the following:

### Secrets
- `GCP_WIF_PROVIDER`: `projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider`
- `GCP_SERVICE_ACCOUNT`: `surrealpolitik-tf-runner@<PROJECT_ID>.iam.gserviceaccount.com`
- `GCP_TFSTATE_BUCKET`: `<PROJECT_ID>-tfstate`
- `GCP_PROJECT_ID`: `<PROJECT_ID>`
- `APPLE_TEAM_ID`: 10-character Apple Developer Team ID
- `APPLE_KEY_ID`: 10-character Sign in with Apple Key ID

### Variables
- `GCP_REGION`: `us-central1`
- `SERVER_IMAGE`: `<REGION>-docker.pkg.dev/<PROJECT_ID>/surrealpolitik/server@sha256:<digest>` (leave unset during section 2.3 bootstrap; set after section 2.4)
- `MIN_INSTANCES`: `0` (set to `1` if you want a warm instance)
- `APPLE_TOKEN_KEY_VERSION`: `1` (bump during key rotation after adding historical keys to `surrealpolitik-apple-token-previous-keys`)
- `APPLE_TOKEN_PREVIOUS_KEYS_ENABLED`: `false` (set to `true` when rotating keys so older stored refresh tokens remain decryptable)

### First Cloud Run deploy and initial schema migration

The server reads `server_deploy_generation` (created by migration M10) during startup, so run the initial migration job before creating the serving revision:

1. Run **Deploy Infrastructure** with `deploy_stage = migrate_job` and `plan_only = true`, verify the plan shows zero secret values, then re-run with `deploy_stage = migrate_job` and `plan_only = false` to create `surrealpolitik-migrate`.
2. Execute the initial database migration job:
   ```bash
   gcloud run jobs execute surrealpolitik-migrate --region="$REGION" --wait
   ```
3. Run **Deploy Infrastructure** with `deploy_stage = full` and `plan_only = true`, then `plan_only = false`, to create `surrealpolitik-server`.

### Token encryption key rotation order

`SURREALPOLITIK_APPLE_TOKEN_PREVIOUS_KEYS` expects comma-separated `version:base64` entries (for example `1:<old-base64-key>`). Because `SURREALPOLITIK_APPLE_TOKEN_KEY` reads secret version `latest`, rotate in this exact order so a cold start never mislabels a key version:

1. Add the current key as `1:<current-base64-key>` (or append `,N:<current-base64-key>`) to `surrealpolitik-apple-token-previous-keys`.
2. Set `APPLE_TOKEN_PREVIOUS_KEYS_ENABLED = true` in GitHub Environment variables and apply (`deploy_stage = full`).
3. Add the new 32-byte base64 key as a new version of `surrealpolitik-apple-token-key`, immediately update `APPLE_TOKEN_KEY_VERSION` to the next integer (for example `2`), and apply so a new revision rolls out with the updated version number.

Note on `.terraform.lock.hcl`: if you later run Terraform locally, commit `infra/.terraform.lock.hcl` to pin exact provider checksums.

## 5. Standard release and deploy sequence

1. **Build and push an immutable server image digest:**
   ```bash
   export IMAGE_REPO="${REGION}-docker.pkg.dev/${PROJECT_ID}/surrealpolitik"
   gcloud builds submit . \
     --config=Server/cloudbuild.yaml \
     --substitutions="_IMAGE=${IMAGE_REPO}/server,_CACHE=${IMAGE_REPO}/server-cache,COMMIT_SHA=$(git rev-parse HEAD)"
   ```
   Set `NEW_IMAGE` to the printed `<IMAGE_REPO>/server@sha256:<digest>`.
2. **Run a dry-run Terraform plan:** In GitHub Actions, run **Deploy Infrastructure** with `plan_only = true`, `deploy_stage = full`, and `image` set to `$NEW_IMAGE`.
3. **Review the plan output:** Confirm the expected resource diff and confirm zero secret values appear in the plan.
4. **Update and run the migration job with the NEW image before serving it:**
   Always update the migration job to `$NEW_IMAGE` before executing it so expand-only schema changes run before the new server revision receives traffic:
   ```bash
   gcloud run jobs update surrealpolitik-migrate \
     --region="$REGION" \
     --image="$NEW_IMAGE"
   gcloud run jobs execute surrealpolitik-migrate --region="$REGION" --wait
   ```
5. **Apply the infrastructure change:** Run **Deploy Infrastructure** with `plan_only = false`, `deploy_stage = full`, and `image` set to `$NEW_IMAGE`. Update the `SERVER_IMAGE` environment variable to `$NEW_IMAGE` once verified.

### Quarterly season rollover job and Cloud Scheduler

When `deploy_stage = full` is active (`enable_cloud_run = true` and `enable_cloud_run_service = true`), Terraform manages the Cloud Run job `surrealpolitik-season-rollover` and the Cloud Scheduler job `surrealpolitik-season-rollover` (within the GCP free tier for up to 3 jobs per billing account). Cloud Scheduler invokes the job on schedule `5 0 1 1,4,7,10 *` (`Etc/UTC`), running `season-rollover --env production` with `surrealpolitik-scheduler` authenticated via OAuth and restricted to `roles/run.invoker` on that job.

During `deploy_stage = bootstrap`, neither the Cloud Run job nor the Cloud Scheduler job is created. During `deploy_stage = migrate_job`, `surrealpolitik-season-rollover` (the Cloud Run job) is created alongside `surrealpolitik-migrate`, while the Cloud Scheduler trigger remains disabled until `deploy_stage = full`.

To run the season rollover job manually for testing or operational drills:

```bash
gcloud run jobs execute surrealpolitik-season-rollover --region="$REGION" --wait
```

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
- [ ] **Deploy survival:** two signed-in players mid-turn after one pick; apply a new Cloud Run revision and verify both reconnect cleanly, pending pick and turn index survive, `room_epoch` increments, and the old revision drains and exits.
- [ ] **Airplane mode on physical device:** 5s (reconnect), 20s (one missed turn), and 45s (2-miss forfeit) match Gate 6 outcomes.
- [ ] **Idle zero-socket:** signed in on Home for 15 minutes shows zero open WebSockets and Cloud Run scales back to 0.
- [ ] **Cold start measurement:** record 5 cold-start timings from scale-to-zero to `hello` to decide whether to keep `min_instances = 0` or raise to `1`.
- [ ] **Backup and restore drill:** verify one automated Cloud SQL backup exists and complete one restore drill to a throwaway instance.
- [ ] GCP Billing Budget alerts ($25 and $50) are active.
