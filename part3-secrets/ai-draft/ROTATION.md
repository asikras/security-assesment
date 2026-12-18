# Zero-downtime rotation of the orders-api database password (generated draft)

1. Enable Secrets Manager automatic rotation on `prod/orders-api/db` every 30 days with the AWS-provided **single-user** rotation Lambda for PostgreSQL. Single-user is simpler: one database user, no extra grants to manage.
2. External Secrets refreshes the Kubernetes Secret `orders-db` every hour (`refreshInterval: 1h`).
3. Install Stakater Reloader and annotate the Deployment with `reloader.stakater.com/auto: "true"`. When the Secret changes, Reloader performs a rolling restart.
4. Because the Deployment uses a rolling update with `maxUnavailable: 0`, there is always at least one healthy pod, so the rotation causes **zero downtime**.
5. Rollback: Secrets Manager keeps the previous version as `AWSPREVIOUS`; restore it with `update-secret-version-stage` if anything breaks.
