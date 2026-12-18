# Zero-downtime rotation of the orders-api database password

## The constraint that drives the design

`orders-api` reads the password **once at pod start**, keeps 3 × 20 pooled connections for hours, and never retries with a new password. So:

- **Single-user rotation causes an outage.** As soon as the password of the one user changes, every *new* connection from a running pod fails until that pod restarts (up to the ESO refresh time plus the restart time, on every pool refill).
- **Approach: alternating users** (AWS `SecretsManagerRDSPostgreSQLRotationMultiUser`, in `terraform/modules/service-secrets/rotation.tf`). Two DB users, `orders_svc` and `orders_svc_clone`. Each rotation changes the password of the user that is **not** in use, tests it, then moves `AWSCURRENT` to it. The user the pods are on is not touched, so running pods keep working. Their credential stops working only at the **next** rotation, 30 days later.

## How and when pods pick up the new value

```
t0          Lambda: set new password on the idle user, test login, move AWSCURRENT
t0 + ≤5m    ESO (refreshInterval 5m) rewrites Secret orders-api-db (DB_USER + DB_PASSWORD)
t0 + ≤6m    Reloader sees the Secret change -> rolling restart (maxSurge 1, maxUnavailable 0)
            each new pod must pass readiness (which opens a DB connection) before an old pod goes
t0 + ~10m   all 3 pods on the new user; old user still valid
t0 + 30d    next rotation changes the OLD user's password  <- the old credential dies only here
```

Why this is safe:

- **Bad new credential:** the new pod never becomes Ready. With `maxUnavailable: 0` the rollout stops and the old pods keep serving.
- **Connection budget during the restart:** at most 4 pods × 20 = 80 connections (`maxSurge: 1`).

## One-time migration from the hand-made secret

Today pods use `orders_app` from the hand-made Secret `orders-api-secrets`. Order of steps:

| # | Step | Impact | Verify |
|---|------|--------|--------|
| 1 | `terraform apply`. Creates the key, the secret `prod/orders-api/db` (seed in a write-only field, not in state), the rotation Lambda (not triggered), the ESO reader role and the CI role. | none | `aws secretsmanager describe-secret --secret-id prod/orders-api/db` shows `RotationEnabled: true` and the KMS key ID |
| 2 | **Bootstrap DB user** (break-glass role, from the bastion, see below). Creates `orders_svc` as a member of `orders_app`, so it has exactly the same privileges. | none | `\du orders_svc` shows `Member of {orders_app}` |
| 3 | `aws secretsmanager rotate-secret --secret-id prod/orders-api/db`. Creates `orders_svc_clone` with a fresh password and moves `AWSCURRENT` to it. The seed value is now `AWSPREVIOUS` and is gone after the next rotation. | none | Lambda log shows `finishSecret: Successfully set AWSCURRENT`; `get-secret-value` (break-glass) has `username = orders_svc_clone` |
| 4 | Argo CD syncs `k8s/platform/` (ESO ServiceAccount, SecretStore, alerts) and `k8s/orders-api/externalsecret-db.yaml`. | none | `kubectl -n orders get externalsecret orders-api-db` shows `SecretSynced / Ready=True`; Secret `orders-api-db` exists |
| 5 | Argo CD syncs the new `deployment.yaml`, which switches to `envFrom: orders-api-db`, the dedicated ServiceAccount and Reloader. Rolling update: old pods run as `orders_app`, new pods as `orders_svc_clone`. **Both logins work.** | rolling restart, no errors | rollout completes; error rate and p99 latency flat |
| 6 | **Checks before the old credential stops working** (list below). | none | all green |
| 7 | `ALTER ROLE orders_app NOLOGIN;` It keeps its privileges as a group role, so the new users still inherit them. | none | no auth failures for 24h |
| 8 | After 7 days: delete Secret `orders-api-secrets`, remove its value from the password manager note, and close the old runbook. | none | `kubectl -n orders get secret orders-api-secrets` returns NotFound |

Step 2 (bootstrap), run once by a platform engineer with the break-glass role:

```bash
# Seed password: read once, piped through, never echoed or written to disk.
SEED=$(aws secretsmanager get-secret-value --secret-id prod/orders-api/db \
        --query SecretString --output text | jq -r .password)
MASTER=$(aws secretsmanager get-secret-value --secret-id "$MASTER_SECRET_ARN" \
        --query SecretString --output text | jq -r .password)

PGPASSWORD="$MASTER" psql "host=orders-db.cluster-xyz.eu-west-1.rds.amazonaws.com dbname=orders user=postgres sslmode=verify-full" \
  -v seed="$SEED" <<'SQL'
CREATE ROLE orders_svc LOGIN PASSWORD :'seed' IN ROLE orders_app;
SQL
unset SEED MASTER
```

Step 3 happens immediately afterwards, so the seed is valid for only a few minutes before rotation replaces it.

## Checks before the old credential stops working

Run at step 6, and in steady state before every rotation. The `ExternalSecretNotSynced`, `ReloaderRestartFailed` and `DbAuthFailures` alerts in `k8s/platform/alerts.yaml` watch the same things continuously.

1. **ESO has the new value:** `kubectl -n orders get externalsecret orders-api-db -o jsonpath='{.status.refreshTime}'` is later than the rotation time, and `Ready=True`.
2. **Every pod started after the Secret changed:** `kubectl -n orders get pods -l app=orders-api -o custom-columns=NAME:.metadata.name,START:.status.startTime`. Every start time is after the refresh time.
3. **No sessions on the old user (the check that matters):**
   ```sql
   SELECT usename, count(*) FROM pg_stat_activity
   WHERE datname = 'orders' GROUP BY usename;
   -- only the AWSCURRENT user may appear; the previous user (or orders_app) must be 0
   ```
4. **No authentication failures** in the RDS log (`password authentication failed for user`) since the rotation.
5. **Connection headroom:** `SELECT count(*) FROM pg_stat_activity;` plus 20 for the surge pod stays below `max_connections`, with room for the other clients.

## Rollback

- **During the migration (steps 5 to 7):**
  1. Revert the Deployment commit in git. Pods go back to `orders-api-secrets` and `orders_app`.
  2. If step 7 already ran, `ALTER ROLE orders_app LOGIN;` too.
- **After a scheduled rotation:** the previous user's password has **not** changed, so moving the label back is safe:
  ```bash
  aws secretsmanager update-secret-version-stage --secret-id prod/orders-api/db \
    --version-stage AWSCURRENT --move-to-version-id <AWSPREVIOUS id> --remove-from-version-id <AWSCURRENT id>
  ```
  ESO and Reloader then roll the pods back within about 6 minutes. With single-user rotation, the same command would point the pods at a password the database no longer accepts.
- **Stop further rotations while you investigate:** `aws secretsmanager cancel-rotate-secret` (allowed only for the Terraform and break-glass role by the secret policy).

## Notes and choices

- **Rotation timing:** Secrets Manager picks a time inside the rotation window. For production, change `rate(30 days)` to a working-hours window (for example `cron(0 9 ? * TUE#1 *)` with `duration = "2h"`), so it happens when people are online. I kept `rate()` to keep the module simple.
- **Object ownership:** tables created at runtime by `orders_svc` or `orders_svc_clone` would belong to that user. Migrations should `SET ROLE orders_app` so objects stay owned by the group role.
- **App change that removes all of this later:** re-read the secret on authentication failure, or use RDS IAM authentication. Until then, restarts are the mechanism.
