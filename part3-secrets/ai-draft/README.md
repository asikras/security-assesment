# AI draft: review before we merge

Last week a teammate asked an AI assistant: *"Design secret management for orders-api on EKS with AWS Secrets Manager, External Secrets, IRSA, GitHub OIDC, and zero-downtime rotation of the Postgres password. Production-ready, least privilege."*

The answer is below, unedited: `terraform/`, `k8s/` and `ROTATION.md`. It validates and looks clean. The teammate wants to merge it as the starting point for the migration.

Your task (Part 3, task 8): review it like a pull request.

- List every problem you would block the merge on, with file + line, what an attacker or an outage would do with it, and the fix (a short diff is enough).
- List anything that is fine even though it looks suspicious, so the teammate does not waste time on it.
- One line: what you would change in how the team uses AI for security work so this does not reach a pull request again.

Deliverable: `part3-secrets/AI-REVIEW.md`.
