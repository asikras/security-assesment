# Part 3: secrets, rotation and delivery guardrails

You have joined the platform team of `learnapp.example` (AWS account `111122223333`, EKS in eu-west-1, Argo CD, GitHub Actions, Terraform). Your manager asks: **"Give us one standard way to handle secrets: stored safely, rotated on a schedule, and easy for developers to use."** You start with one service, `orders-api`. Your result becomes the template for about 25 other services. Nothing is applied anywhere; you work on the files in this folder.

## Starting point

- `orders-api` reads its database password from a Kubernetes Secret named `orders-api-secrets`. A platform engineer created that Secret by hand when the service was launched. The current process is written down in `platform-gitops/docs/secrets-runbook.md`.
- The other services follow the same habit. There is no inventory of secrets and no rotation schedule.
- GitHub Actions deploys with a long-lived IAM user, `gha-deploy`. Its access key is stored as a repository secret.
- Apps read secrets from environment variables (`secretKeyRef`). Pods are not restarted when a secret changes.
- **Database:** Postgres on RDS (`orders-db`). `orders-api` runs **3 replicas**, each with a **connection pool of 20**. The pool keeps its open connections for hours. **New connections use the password that the process read at pod start.** The app does not re-read the password and does not retry with a new one after an authentication failure.
- **Team:** 3 platform engineers. Developers say that adding a secret takes two days and a ticket.
- The GitHub repository `learnapp/platform-gitops` was created in 2023.

Sample files are in `platform-gitops/` and a Terraform starter is in `terraform/`. All names, IDs and values are fictional.

## Tasks

1. **Findings.** Review the files in `platform-gitops/` together with the starting point above. List what is wrong today, by severity (Critical / High / Medium / Low), with evidence (file and line) and one line on why it matters.
2. **Target design.** One diagram (ASCII or Mermaid) from the current state to the target: where secrets are stored, how they reach a pod, how pods and the CI pipeline authenticate to AWS, and who can read what. The working example in task 3 assumes AWS Secrets Manager with External Secrets Operator. In a few lines, say why that fits a three-person platform team, or which alternative you would choose instead and why (for example SOPS with KMS, HashiCorp Vault or Sealed Secrets).
3. **Working example.** Terraform in `terraform/` for the target design: where the `orders-api` database secret is stored and how it is encrypted, the role that the `orders-api` pods use to read it, the role that GitHub Actions uses to deploy without a long-lived key, and the rotation configuration for the database password. Access must be least privilege. We read the trust policies and the key policy line by line. The code must be valid.
4. **Zero-downtime rotation of the `orders-api` database password.** Describe your approach, how and when the pods pick up the new value, the exact order of steps, and what you check before the old credential stops working. Write the manifests you need in `k8s/`.
5. **Rollout plan in phases**, for `orders-api` first and then the other services. What you do first, what you measure, the rollback for each phase, and how the existing secrets get rotated without a big bang.
6. **Developer guide** (400 words at most): "Add a new secret in 3 steps". Target: a developer ships a new secret the same day, without a ticket, and without seeing production values they do not need.
7. **Delivery guardrails for Argo CD and CI.** Today every app runs in the Argo CD `default` project, and CI uses the same static key for every pull request. Write:
   - an `AppProject` for the `orders` team in `argocd/`, with the matching RBAC policy lines: who may view, sync and roll back, in staging and in production;
   - a corrected `deploy.yml` in `ci/`;
   - in `ci/README.md`, five lines on how a change travels from a developer's pull request to production, and where a leaked secret or a bad image is stopped on the way.
8. **Review an AI-generated design.** See `ai-draft/README.md`.

## Deliverables

```
part3-secrets/FINDINGS.md   part3-secrets/DESIGN.md   part3-secrets/terraform/   part3-secrets/k8s/
part3-secrets/ROTATION.md   part3-secrets/PLAN.md     part3-secrets/DEV-GUIDE.md
part3-secrets/argocd/       part3-secrets/ci/         (with ci/README.md)
part3-secrets/AI-REVIEW.md  (task 8, see ai-draft/README.md)
```

Nothing in your submission may contain a real secret. Say what you cut and why. If you run short of time, the order of importance is 3, 4, 1, 8, 7, 5, 6, 2.
