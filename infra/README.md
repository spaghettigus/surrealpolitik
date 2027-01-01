# Surrealpolitik Infrastructure (`infra/`)

Terraform configuration for running the Surrealpolitik match server on Google Cloud Run (Gen2) with Cloud SQL for PostgreSQL 18, Cloud Scheduler quarterly season rollovers, Artifact Registry, and Secret Manager.

Secret values never enter Terraform configuration or state. Terraform creates only the Secret Manager containers; the operator populates secret versions and the PostgreSQL user directly with `gcloud`.

## 1. Architecture, Environments, and Monthly Cost

Each environment lives in its own isolated GCP project (for example `surrealpolitik-production`, and optionally `surrealpolitik-staging` once live App Store traffic warrants a dedicated rehearsal environment).

Before public launch, running a single `production` project is enough: local Docker Postgres 18 and GitHub Actions CI cover pre-deploy verification, and adding `staging` later requires only creating a second GCP project and GitHub Environment with zero Terraform refactors.

Single-instance Cloud Run (`max_instance_count = 1`, 1 vCPU, 512 MiB, `cpu_idle = true`) plus zonal `db-f1-micro` PostgreSQL 18 with 10 GB PD-SSD, 7-day WAL point-in-time recovery (production), and Cloud SQL Unix domain socket (no VPC connector or Global Load Balancer required).

| Traffic profile | Estimated monthly cost (USD) | Notes |
|---|---|---|
| Low traffic / Internal TestFlight (`min_instances = 0`) | ~$10 | Mostly Cloud SQL (`db-f1-micro` + 10 GB SSD + PITR); Cloud Run and Scheduler stay largely inside free tier |
| ~100 DAU (`min_instances = 0`) | ~$26 | Active WebSocket hours plus Cloud SQL and light egress |
| Hard ceiling (1 instance busy 24/7) | ~$71 to $76 | `max_instance_count = 1` caps Cloud Run compute spend |
| Optional warm instance (`min_instances = 1`) | +$9.86 | Eliminates cold starts on idle periods |
| Optional second `staging` project (`min_instances = 0`, PITR off) | +~$10 | Separate GCP project mirroring production |

Set two GCP Billing Budget alerts immediately after linking billing to the project:

1. In Google Cloud Console, open **Billing > Budgets & alerts > Create budget**.
2. Create a monthly budget at **$25** (alerts at 50%, 90%, 100%) and a second budget at **$50** (alerts at 50%, 90%, 100%).
3. Confirm email notifications are enabled for the billing administrator account.

## 2. Fresh Install From Zero

Run every step below once per environment (`ENVIRONMENT=production` first; repeat with `ENVIRONMENT=staging` later if you add a staging project).

### 2.1 Create the GCP project, link billing, enable APIs, and create state bucket

```bash
export ENVIRONMENT="production"                       # or "staging"
export PROJECT_ID="surrealpolitik-${ENVIRONMENT}"     # globally unique GCP project ID
export BILLING_ACCOUNT_ID="XXXXXX-XXXXXX-XXXXXX"      # from: gcloud billing accounts list
export REGION="us-central1"
export TFSTATE_BUCKET="${PROJECT_ID}-tfstate"
export GITHUB_REPO="spaghettigus/surrealpolitik"

gcloud projects create "$PROJECT_ID" --name="$PROJECT_ID"
gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT_ID"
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

Create a dedicated Terraform runner service account and bind GitHub Actions OIDC to it so CI authenticates without long-lived JSON keys. Use `roles/iam.serviceAccountCreator` (instead of `serviceAccountAdmin`) so the runner cannot modify IAM policies on unrelated service accounts (deletion is granted separately after bootstrap: `roles/iam.serviceAccountDeleter` on the two runtime accounts only, section 2.4), use a custom secrets-metadata role (without `secretmanager.versions.access`), and restrict WIF OIDC tokens to `refs/heads/main` and this project's target GitHub Environment (`${ENVIRONMENT}`):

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
  roles/cloudscheduler.admin \
  "projects/${PROJECT_ID}/roles/surrealpolitikSecretContainerAdmin" \
  roles/artifactregistry.admin \
  roles/monitoring.admin \
  roles/iam.serviceAccountCreator \
  roles/serviceusage.serviceUsageAdmin; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${TF_RUNNER_SA}" \
    --role="$role"
done
# Optional (only when setting ENABLE_LOAD_BALANCER=true later):
#   roles/compute.loadBalancerAdmin, roles/compute.securityAdmin, roles/storage.admin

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
  --attribute-condition="assertion.repository == '${GITHUB_REPO}' && assertion.ref == 'refs/heads/main' && assertion.environment == '${ENVIRONMENT}'"

gcloud iam service-accounts add-iam-policy-binding "$TF_RUNNER_SA" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-pool/attribute.repository/${GITHUB_REPO}"
```

Save the Workload Identity Provider resource name for GitHub Environment setup:

```text
projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider
```

### 2.3 Configure the GitHub Environment (`production` or `staging`)

In GitHub, open **Settings > Environments**, create an environment named `production` (or `staging`), restrict **Deployment branches and tags** to `main` only (optionally adding required reviewers on `production`), and configure:

**Secrets:**
- `GCP_WIF_PROVIDER`: `projects/<PROJECT_NUMBER>/locations/global/workloadIdentityPools/github-pool/providers/github-provider`
- `GCP_SERVICE_ACCOUNT`: `surrealpolitik-tf-runner@<PROJECT_ID>.iam.gserviceaccount.com`
- `GCP_TFSTATE_BUCKET`: `<PROJECT_ID>-tfstate`
- `GCP_PROJECT_ID`: `<PROJECT_ID>`
- `APPLE_TEAM_ID`: 10-character Apple Developer Team ID
- `APPLE_KEY_ID`: 10-character Sign in with Apple Key ID
- `ALERT_EMAIL`: operator email address for `$0/mo` built-in Cloud Monitoring alerts (5xx spike, uptime check, season rollover failure, Cloud SQL disk and connection alerts)

**Variables:**
- `GCP_REGION`: `us-central1`
- `SERVER_IMAGE`: `<REGION>-docker.pkg.dev/<PROJECT_ID>/surrealpolitik/server@sha256:<digest>` (leave unset during section 2.4 bootstrap; set after section 2.5)
- `MIN_INSTANCES`: `0` (set to `1` if you want a warm instance)
- `SHARE_BASE_URL`: `https://api.surrealpolitik.surrealdente.com` (base HTTPS URL for Friend Challenge Universal Links `/c/<code>`)
- `ENABLE_LOAD_BALANCER`: `false` (`~$10/mo` direct Cloud Run launch mode; set `true` later when traffic justifies Global External ALB + Cloud Armor + GCS CDN at `+$24/mo`)
- `SERVICE_DELETION_PROTECTION`: defaults `true` on `production`, `false` on `staging`
- `APPLE_TOKEN_KEY_VERSION`: `1` (bump during key rotation after adding historical keys to `surrealpolitik-apple-token-previous-keys`)
- `APPLE_TOKEN_PREVIOUS_KEYS_ENABLED`: `false` (set to `true` when rotating keys so older stored refresh tokens remain decryptable)
- `PURCHASES_ENABLED`: `false` (keep `false` for v1.0 launch; set to `true` on Election Day 1 after populating `surrealpolitik-apple-root-ca-pems` and enabling `APPLE_ROOT_CA_PEMS_ENABLED = true`)
- `ALLOW_SANDBOX_IAP`: `true` (defaults `true` because Apple App Review and TestFlight test purchases in Sandbox against the production binary; set to `false` only when explicitly rejecting Sandbox receipts after review)
- `APPLE_ROOT_CA_PEMS_ENABLED`: `false` (set to `true` once `surrealpolitik-apple-root-ca-pems` has a populated secret version; Terraform requires this to be `true` whenever `PURCHASES_ENABLED = true`)
- Optional overrides: `DB_DELETION_PROTECTION` (defaults to `true` on `production`, `false` on `staging`), `DB_PITR_ENABLED` (defaults to `true` on `production`, `false` on `staging`).
- Optional pinned secret versions (each defaults to `1`; `latest` is rejected):
  - `DB_PASSWORD_SECRET_VERSION`
  - `APPLE_PRIVATE_KEY_SECRET_VERSION`
  - `APPLE_TOKEN_KEY_SECRET_VERSION`
  - `APPLE_TOKEN_PREVIOUS_KEYS_SECRET_VERSION`
  - `APPLE_ROOT_CA_PEMS_SECRET_VERSION`
  - `MODERATION_PEPPER_SECRET_VERSION`

### 2.4 Run bootstrap apply and bind runtime service-account impersonation

**Deploy Infrastructure** always deploys in two steps:

1. Run it from GitHub Actions with `plan_only = true`. Review the plan and note the `plan_run_id` it prints (also in the run summary).
2. Run it again with `plan_only = false`, that `plan_run_id`, the same `environment` and `deploy_stage`, and `image` left empty. It applies exactly the reviewed plan.

The saved plan is kept privately in `gs://${TFSTATE_BUCKET}/surrealpolitik/<environment>/plans/<plan_run_id>/`, never in GitHub artifacts. A successful apply removes it (bucket versioning still keeps noncurrent copies). The plan locks every input, so after changing a GitHub variable or secret, or after `main` moves, plan again.

Bootstrap first: use `environment = production` and `deploy_stage = bootstrap` for both steps.

Bootstrap creates Artifact Registry, Cloud SQL (PostgreSQL 18 + database), Secret Manager containers, and the three runtime service accounts (`surrealpolitik-server`, least-privilege `surrealpolitik-jobs` for migrate/rollover with DB-password-only secret access, and `surrealpolitik-scheduler`) without creating Cloud Run or Cloud Scheduler yet. The workflow refuses `deploy_stage = bootstrap` or `migrate_job` if the plan would delete any existing resource.

After bootstrap completes, grant `roles/iam.serviceAccountUser` and `roles/iam.serviceAccountDeleter` on ALL THREE runtime service accounts (scoped to those three accounts, never project-wide). The first lets Terraform deploy Cloud Run revisions/jobs and attach the scheduler OAuth identity; the second lets it delete or replace those accounts, which `roles/iam.serviceAccountCreator` cannot do:

```bash
for sa in surrealpolitik-server surrealpolitik-jobs surrealpolitik-scheduler; do
  for role in roles/iam.serviceAccountUser roles/iam.serviceAccountDeleter; do
    gcloud iam service-accounts add-iam-policy-binding \
      "${sa}@${PROJECT_ID}.iam.gserviceaccount.com" \
      --project="$PROJECT_ID" \
      --role="$role" \
      --member="serviceAccount:${TF_RUNNER_SA}"
  done
done
```

### 2.5 Build and push the first server image

Submit the first release container build to Cloud Build using `Server/cloudbuild.yaml` (pass `COMMIT_SHA` explicitly because manual `gcloud builds submit` leaves it unset):

```bash
export IMAGE_REPO="${REGION}-docker.pkg.dev/${PROJECT_ID}/surrealpolitik"

gcloud builds submit . \
  --config=Server/cloudbuild.yaml \
  --substitutions="_IMAGE=${IMAGE_REPO}/server,_CACHE=${IMAGE_REPO}/server-cache,COMMIT_SHA=$(git rev-parse HEAD)"
```

Record the resulting immutable `@sha256:...` digest and save it as the `SERVER_IMAGE` variable in the GitHub Environment:

```bash
gcloud artifacts docker images list \
  "${IMAGE_REPO}/server" \
  --include-tags --sort-by="~UPDATE_TIME" --limit=5
```

### 2.6 Populate Cloud SQL user and Secret Manager versions

Run these commands after bootstrap creates `surrealpolitik-pg` and the Secret Manager containers, and before running `deploy_stage = migrate_job`. None of these commands echo secret values to stdout.

```bash
# 1. Database password + Postgres application user
umask 077
TMP_DB_PASS="$(mktemp)"
trap 'rm -f "$TMP_DB_PASS"' EXIT

openssl rand -base64 32 | tr -d '\n' > "$TMP_DB_PASS"
gcloud secrets versions add surrealpolitik-db-password --data-file="$TMP_DB_PASS"
gcloud sql users create surrealpolitik \
  --instance=surrealpolitik-pg \
  --password="$(cat "$TMP_DB_PASS")"
rm -f "$TMP_DB_PASS"

# 2. 32-byte base64 AES-256-GCM token encryption key
openssl rand -base64 32 | tr -d '\n' | \
  gcloud secrets versions add surrealpolitik-apple-token-key --data-file=-

# 3. Dedicated 32-byte base64 HMAC pepper for abuse-prevention suspensions (required in production)
openssl rand -base64 32 | tr -d '\n' | \
  gcloud secrets versions add surrealpolitik-moderation-pepper --data-file=-

# 4. Sign in with Apple .p8 private key (uploaded byte-for-byte; do not strip newlines)
gcloud secrets versions add surrealpolitik-apple-private-key \
  --data-file="/path/to/AuthKey_YOURKEYID0.p8"

# 5. Apple Root CA - G3 PEM for StoreKit 2 x5c JWS verification (before enabling PURCHASES_ENABLED)
curl -fsSL "https://www.apple.com/certificateauthority/AppleRootCA-G3.cer" | \
  openssl x509 -inform der -outform pem | \
  gcloud secrets versions add surrealpolitik-apple-root-ca-pems --data-file=-

# 6. Verify metadata only (never values)
for s in surrealpolitik-db-password surrealpolitik-apple-token-key surrealpolitik-moderation-pepper surrealpolitik-apple-private-key surrealpolitik-apple-root-ca-pems; do
  gcloud secrets versions list "$s" --limit=1
done
```

The first version added to each secret is `1`, which matches the pinned defaults. Check the numbers in the list output; if one is not `1`, set its `*_SECRET_VERSION` GitHub Environment variable (section 2.3).

### 2.7 Run initial database migration and launch Cloud Run + Cloud Scheduler

The server reads `server_deploy_generation` (created by migration M10) during startup, so run the initial migration job before creating the serving revision:

1. Run **Deploy Infrastructure** with `environment = production`, `deploy_stage = migrate_job`, `plan_only = true`, verify zero secret values in the plan, then run with `plan_only = false` and that `plan_run_id` to create `surrealpolitik-migrate` and `surrealpolitik-season-rollover`.
2. Execute the initial migration job:
   ```bash
   gcloud run jobs execute surrealpolitik-migrate --region="$REGION" --wait
   ```
3. Run **Deploy Infrastructure** with `environment = production`, `deploy_stage = full`, `plan_only = true`, then `plan_only = false` with that `plan_run_id`, to create `surrealpolitik-server` and the quarterly Cloud Scheduler trigger (`surrealpolitik-season-rollover`).

`infra/.terraform.lock.hcl` pins the exact Google provider version and checksums, so every plan and apply uses the same provider. To upgrade, run `terraform init -upgrade` and commit the updated file.

## 3. Custom Domain Cutover (`api.surrealpolitik.surrealdente.com`)

Start Internal TestFlight on the default Cloud Run `*.run.app` URL (`terraform output service_url`). When ready for external TestFlight / App Store launch, attach `api.surrealpolitik.surrealdente.com` directly to Cloud Run (free Google-managed TLS, zero Load Balancer cost):

1. Verify domain ownership for `surrealdente.com` in Google Cloud Search Console / Cloud Run domain mappings if not already verified under the GCP project.
2. Create the Cloud Run domain mapping:
   ```bash
   gcloud beta run domain-mappings create \
     --service=surrealpolitik-server \
     --domain="api.surrealpolitik.surrealdente.com" \
     --region="$REGION"
   ```
3. Add the exact `CNAME` (or `A`/`AAAA`) DNS record printed by `gcloud beta run domain-mappings describe --domain="api.surrealpolitik.surrealdente.com" --region="$REGION"` in your DNS provider for `surrealdente.com`.
4. Wait for the managed TLS certificate status to reach `Ready`, then verify `https://api.surrealpolitik.surrealdente.com/healthz/ready` returns `200`.
5. Update the Sign in with Apple Server-to-Server notification URL in Apple Developer Portal to `https://api.surrealpolitik.surrealdente.com/v1/apple/notifications` and remove any `SURREALPOLITIK_SERVER_URL` override from `App/Config/Local.xcconfig` so Release archives use the production default.

## 4. Day-2 Maintenance and Operations

### 4.1 Routine server release

1. **Build and push an immutable server image digest:**
   ```bash
   export IMAGE_REPO="${REGION}-docker.pkg.dev/${PROJECT_ID}/surrealpolitik"
   gcloud builds submit . \
     --config=Server/cloudbuild.yaml \
     --substitutions="_IMAGE=${IMAGE_REPO}/server,_CACHE=${IMAGE_REPO}/server-cache,COMMIT_SHA=$(git rev-parse HEAD)"
   ```
   Copy the resulting `<IMAGE_REPO>/server@sha256:<digest>` into `NEW_IMAGE`.
2. **Run expand-only migrations via `deploy_stage = prepare_release` BEFORE planning `full`:** Run **Deploy Infrastructure** with `environment = production`, `deploy_stage = prepare_release`, `plan_only = true`, and `image = $NEW_IMAGE`, then apply that `plan_run_id`. `prepare_release` keeps `surrealpolitik-server` on the current `SERVER_IMAGE` while updating `surrealpolitik-migrate` and `surrealpolitik-season-rollover` to `$NEW_IMAGE` via `jobs_image` (zero deletions, zero plan/apply drift) and immediately runs `gcloud run jobs execute surrealpolitik-migrate --wait`. (On an existing live project adding `surrealpolitik-moderation-pepper` for the first time, temporarily set `MODERATION_PEPPER_ENABLED=false` during a rollout to create the secret container, populate version `1`, then flip back to `true`.)
3. **Preview full rollout:** Run **Deploy Infrastructure** with `environment = production`, `plan_only = true`, `deploy_stage = full`, and `image = $NEW_IMAGE`. Confirm the expected diff and zero secret values, and note the `plan_run_id`.
4. **Roll out the new Cloud Run revision and update remaining jobs:** Run **Deploy Infrastructure** with `plan_only = false`, `deploy_stage = full`, the `plan_run_id` from step 3, and `image` empty (the saved plan already holds `$NEW_IMAGE`; the workflow fails closed if the deployed `surrealpolitik-migrate` job image does not match `$NEW_IMAGE`). Save `$NEW_IMAGE` as the `SERVER_IMAGE` GitHub Environment variable once `/healthz/ready` is healthy.
5. **Deploy handoff check:** Active matches automatically bump `server_deploy_generation`, notify the previous revision to drain gracefully, and reconnect clients on the new revision.

### 4.2 Rolling back a bad server release

Schema migrations are expand-only, so rolling back the serving revision does not require downgrading Postgres:

1. List recent revisions:
   ```bash
   gcloud run revisions list --service=surrealpolitik-server --region="$REGION" --limit=5
   ```
2. Shift 100% traffic immediately back to the previous healthy revision:
   ```bash
   gcloud run services update-traffic surrealpolitik-server \
     --region="$REGION" \
     --to-revisions="<PREVIOUS_REVISION>=100"
   ```
3. Reconcile Terraform state by setting `SERVER_IMAGE` back to the last known-good `@sha256:...` digest and running **Deploy Infrastructure** with `deploy_stage = full`: `plan_only = true`, then `plan_only = false` with that `plan_run_id` (section 2.4).
   An old revision keeps the secret versions it was created with, so it needs them to stay enabled and valid.

### 4.3 Adding an optional `staging` environment later

Once live players are on the App Store and you want a dedicated pre-release rehearsal server:

1. Repeat section 2 with `ENVIRONMENT=staging` and `PROJECT_ID=surrealpolitik-staging`. The workflow automatically uses state prefix `surrealpolitik/staging/terraform/state`, sets `db_deletion_protection = false`, and sets `db_point_in_time_recovery_enabled = false`.
2. Optionally grant `surrealpolitik-staging`'s Cloud Run service agent `roles/artifactregistry.reader` on `surrealpolitik-production`'s Artifact Registry repo so the exact same `@sha256` digest built once promotes from `staging` to `production`.
3. Map `api.staging.surrealpolitik.surrealdente.com` (or use `staging`'s `*.run.app` URL) and point TestFlight rehearsal builds at it via `App/Config/Local.xcconfig`.

### 4.4 Secret rotation

Cloud Run reads pinned secret version numbers, so adding a version changes nothing until you update the matching `*_SECRET_VERSION` GitHub Environment variable and deploy with `deploy_stage = full` (plan, then apply the `plan_run_id`). Find version numbers with `gcloud secrets versions list <secret>`.

**AES-256-GCM Apple token encryption key.** `APPLE_TOKEN_KEY_VERSION` is the key's label stored with each token; it is not the Secret Manager version number.

1. Build the new previous-keys value, `<key-version>:<base64-key>` for the current key, in a private temp file:
   ```bash
   export OLD_KEY_VERSION="1"            # current APPLE_TOKEN_KEY_VERSION
   export OLD_KEY_SECRET_VERSION="1"     # current APPLE_TOKEN_KEY_SECRET_VERSION
   umask 077
   TMP_KEYS="$(mktemp)"
   trap 'rm -f "$TMP_KEYS"' EXIT
   {
     printf '%s:' "$OLD_KEY_VERSION"
     gcloud secrets versions access "$OLD_KEY_SECRET_VERSION" --secret=surrealpolitik-apple-token-key
   } > "$TMP_KEYS"
   ```
   If earlier keys are already in `surrealpolitik-apple-token-previous-keys`, keep them: write that secret's pinned version first, then a comma, then the entry above. The list must not contain the new key version.
2. Add both secret versions:
   ```bash
   gcloud secrets versions add surrealpolitik-apple-token-previous-keys --data-file="$TMP_KEYS"
   openssl rand -base64 32 | tr -d '\n' | \
     gcloud secrets versions add surrealpolitik-apple-token-key --data-file=-
   rm -f "$TMP_KEYS"
   ```
3. Change all four variables together: `APPLE_TOKEN_PREVIOUS_KEYS_ENABLED = true`, `APPLE_TOKEN_PREVIOUS_KEYS_SECRET_VERSION`, `APPLE_TOKEN_KEY_SECRET_VERSION`, and `APPLE_TOKEN_KEY_VERSION` (next integer, for example `2`).
4. Plan and apply once. One new revision gets the new key, its label, and the old keys together, so a cold start never mislabels a key. Do not split these across deploys.

**Database password.** Between step 3 and the new revision serving, new database connections that use the old password fail. Keep that window short, and stay clear of the quarterly rollover (section 4.5).

1. Generate the password into a private temp file and add it as a new secret version:
   ```bash
   umask 077
   TMP_DB_PASS="$(mktemp)"
   trap 'rm -f "$TMP_DB_PASS"' EXIT
   openssl rand -base64 32 | tr -d '\n' > "$TMP_DB_PASS"
   gcloud secrets versions add surrealpolitik-db-password --data-file="$TMP_DB_PASS"
   ```
2. Set `DB_PASSWORD_SECRET_VERSION` to the new number, run the plan (`plan_only = true`), and review it.
3. Change the Postgres password, then apply that `plan_run_id` immediately:
   ```bash
   gcloud sql users set-password surrealpolitik --instance=surrealpolitik-pg --password="$(cat "$TMP_DB_PASS")"
   rm -f "$TMP_DB_PASS"
   ```
4. Confirm `/healthz/ready` returns `200`, then disable the previous secret version. Revisions from before the rotation can no longer reach the database, so do not roll back to them.

**Apple Sign-In `.p8` key.**

1. Upload the new `.p8` file as a new version of `surrealpolitik-apple-private-key`.
2. Change `APPLE_KEY_ID` (secret) and `APPLE_PRIVATE_KEY_SECRET_VERSION` (variable) together, then plan and apply once.
3. Verify Sign in with Apple succeeds, then revoke the old key in Apple Developer Portal and disable the old secret version.

### 4.5 Quarterly season rollover operations

`surrealpolitik-season-rollover` runs automatically at `00:05 UTC` on January 1, April 1, July 1, and October 1 via Cloud Scheduler (`5 0 1 1,4,7,10 *`, `Etc/UTC`). It connects with DB credentials only (`LaunchArguments.serves == false`), so it never claims `server_deploy_generation` or drains active matches.

Check recent executions or trigger an idempotent manual run (safe to re-run at any time; a completed season is a no-op):

```bash
gcloud run jobs executions list \
  --job=surrealpolitik-season-rollover \
  --region="$REGION" \
  --limit=5

gcloud run jobs execute surrealpolitik-season-rollover \
  --region="$REGION" \
  --wait
```

### 4.6 Backups, PITR restore drill, and scaling

- **List daily backups:**
  ```bash
  gcloud sql backups list --instance=surrealpolitik-pg
  ```
- **Restore drill (always clone into a throwaway instance; never overwrite production in place):**
  ```bash
  gcloud sql instances clone surrealpolitik-pg surrealpolitik-pg-drill \
    --point-in-time="2026-12-29T00:00:00Z"
  # Verify schema/row counts, then delete the throwaway instance when done:
  gcloud sql instances delete surrealpolitik-pg-drill
  ```
- **Warm instance / scaling:** Set `MIN_INSTANCES = 1` in GitHub Environment variables to eliminate cold starts (+~$9.86/mo). If concurrent load approaches `db-f1-micro` connection limits (`~25 max_connections`), raise `db_tier` in Terraform (for example `db-g1-small` or `db-custom-1-3840`) before increasing `db_pool_size`.

### 4.7 Logs and health triage

```bash
# Live probes
curl -i "https://<service-url-host>/healthz/live"
curl -i "https://<service-url-host>/healthz/ready"

# Recent Cloud Run logs
gcloud run services logs read surrealpolitik-server \
  --region="$REGION" \
  --limit=100
```

## 5. Apple Developer, Website URLs, and Internal TestFlight Checklist

1. **App ID:** In Apple Developer Portal, verify `com.surrealdente.surrealpolitik` has the **Sign in with Apple** capability enabled (Primary App ID).
2. **Sign in with Apple Key:** Create a key with Sign in with Apple enabled, download the `.p8` file once, upload it to `surrealpolitik-apple-private-key` (section 2.6), and record the 10-character Key ID.
3. **Server-to-Server notification URL:** In the App ID's Sign in with Apple configuration, set:
   ```text
   https://<service-url-host>/v1/apple/notifications
   ```
   Use the Terraform `service_url` (`*.run.app`) for Internal TestFlight, then switch to `https://api.surrealpolitik.surrealdente.com/v1/apple/notifications` after section 3.
4. **Public website pages (required for App Store Connect — always include trailing slashes on `surrealdente.com`):**
   - Privacy Policy: `https://surrealdente.com/surrealpolitik/privacy/` (linked in-app from Account Sheet)
   - Support: `https://surrealdente.com/surrealpolitik/support/`
   - Terms of Service: `https://surrealdente.com/surrealpolitik/terms/` (linked in-app from Account Sheet & Pass Purchase Sheet)
   - Marketing (optional): `https://surrealdente.com/surrealpolitik/`
5. **Local Xcode config:** Create gitignored `App/Config/Local.xcconfig` with your Team ID and optional server URL override (note `/$()/` escapes `//` so Xcode does not treat it as a comment):
   ```xcconfig
   DEVELOPMENT_TEAM = YOURTEAMID
   SURREALPOLITIK_SERVER_URL = https:/$()/<service-url-host>
   ```
6. **Archive and upload:** In Xcode, select **Any iOS Device (arm64)**, run **Product > Archive**, and distribute to **App Store Connect > TestFlight** for Internal Testing.

## 6. Gate 7 Live Verification Checklist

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
- [ ] **Backup and restore drill:** verify one automated Cloud SQL backup exists and complete one clone restore drill to a throwaway instance.
- [ ] GCP Billing Budget alerts ($25 and $50) are active.
