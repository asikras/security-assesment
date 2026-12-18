# Rollout plan

**Constraints:** 3 platform engineers, about 25 services, no inventory. Order of work: close the open exposures first, then prove the pattern on one service, then repeat it in waves, and enforce it last. No big bang: each secret is rotated when its service moves, not all on one day.

## Phase 0: this week (stop the bleeding)

| Day | Action | Rollback |
|---|---|---|
| Mon | **Revoke and reissue the PSP live key** (`apps/payments/values.yaml:9`) with the provider. Add `payments` to `services.auto.tfvars`, then a platform engineer (break-glass role) writes the new key into `prod/payments/app` with `put-secret-value`, and the key is removed from `values.yaml`. Revoking the key is what matters; a git history rewrite is optional. | The old key is revoked by design. Payments keeps the new key through a hand-made Secret until Phase 2. |
| Mon | **Cut CI's blast radius.** Remove the `pull_request` trigger from `deploy.yml` and reduce the `gha-deploy` policy to ECR push on known repos, with no `secretsmanager:*`. Check CloudTrail for the key's past `GetSecretValue` calls. | Re-attach the old policy (kept as JSON in git). |
| Tue | **Switch CI to OIDC** (`terraform/iam-github-actions.tf`, `ci/deploy.yml`). Deactivate the `gha-deploy` access key, delete it after 7 days, then delete the user and the repository secrets. | Reactivate the key (deactivated, not deleted). |
| Tue | **Close the human paths.** Restrict the "prod secrets" password-manager note to the 3 platform engineers. Stop sending values over DM (announce it, link the dev guide draft). Replace cluster-admin kubeconfigs on laptops with SSO and namespace RBAC. | n/a (access reduction only) |
| Wed | **Inventory, names only.** Script over `kubectl get secrets -A` plus Deployment `secretKeyRef`/`envFrom` lists each secret, its owning service, age and keys. Run TruffleHog over the full git history. Output: `inventory.csv`, ranked by impact (payments, DB, third-party keys first). | n/a |
| Thu | **Install ESO and Reloader** with Argo CD (platform project) in **staging**. Create the `orders` AppProject and RBAC (`argocd/`). | Uninstall (nothing depends on them yet). |
| Fri | **`terraform apply`** for `orders-api` in staging, then run the migration in `ROTATION.md` steps 1-7 **in staging**. | `ROTATION.md` rollback |

**Measure:**
- static IAM keys used by CI: target 0
- verified secrets found by TruffleHog in the tree: target 0
- inventory coverage: number of services listed out of 25

## Phase 1: orders-api in prod (week 2)

- **Prod:** `ROTATION.md` steps 1-8, on a Tuesday morning. Trigger the second rotation by hand one week later, so the full alternating cycle is proven while people are watching.
- **Measure:**
  - authentication failures during rotation: target 0
  - `ExternalSecret` sync errors: target 0
  - error rate and p99 latency during the Reloader restart: no change
  - time from rotation to all pods on the new user: target under 15 min
- **Rollback:** revert the Deployment commit, so pods go back to `orders-api-secrets`/`orders_app`, and run `ALTER ROLE orders_app LOGIN`. Keep the hand-made Secret for 7 days so this stays possible.
- **Exit:** two successful rotations with no auth errors. The module and the dev guide are then frozen as the template.

## Phase 2: the other ~24 services in waves (weeks 3-8)

- **Waves of about 5 services a week**, highest risk first: payments, other DB-backed services, then third-party keys, then internal tokens. Each service team does the move themselves with `DEV-GUIDE.md`; platform reviews the PR. That is the step that removes the 2-day ticket.
- **Per service, the migration is also its rotation:**
  - `postgres` secrets get a new user through the bootstrap and alternating users. The old hand-made user goes `NOLOGIN` after the `pg_stat_activity` check.
  - Third-party keys get a **new** value from the vendor, never a copy of the old one, which may sit in DMs and the password manager. A platform engineer writes it into `prod/<service>/app`, and the old value is revoked once the pods run on the new one.
  - Other secrets use the random password Terraform generates when the service is added.
- **Measure (weekly):**
  - share of services on ESO
  - share of secrets with an owner and a rotation type
  - age of the oldest unrotated secret
  - lead time to add a secret: target same day
- **Rollback:** per service, the same as Phase 1. The old Secret stays for 7 days and the old credential is disabled, not dropped, until then.

## Phase 3: enforce (weeks 8-10)

- **Admission policy (Kyverno):** in app namespaces, deny any `Secret` not created by ESO (owner reference to an `ExternalSecret`), and deny `ClusterSecretStore` use.
- **Argo CD:** an AppProject per team, and an empty `default` project (`sourceRepos: []`).
- **AWS:**
  - SCP: deny `iam:CreateAccessKey` except for a break-glass role.
  - Config rule: flag access keys older than 90 days.
- **CI:** TruffleHog and Trivy become required checks on every repo, with org-level push protection on.
- **Then:** delete the "prod secrets" note and archive the old runbook.
- **Measure:**
  - admission denials: expected at first, then 0
  - services outside the pattern: target 0
- **Rollback:** switch the Kyverno policies from `Enforce` to `Audit`.

## Not in scope / cut

- **RDS IAM authentication and app-side re-read of credentials:** they remove the restart dependency, but each needs app changes in 25 services. Proposed as a follow-up after Phase 2.
- **Multi-region secret replicas:** not needed for a single-region EKS.
