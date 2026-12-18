# learnapp: platform security design

**Bottom line.** Two intrusions are live and nobody was paged. Months 0–2 stop the bleeding and close routes around our controls, 2–4 make the secure path the default, 4–6 prove controls operate before the SOC 2 window opens.

## 1. Target

Boxes are trust boundaries: crossing one requires an authenticated identity. Dotted lines: logs and evidence.

```mermaid
flowchart TD
  U([Customers])-->WAF
  ST([Staff])-->SSO
  subgraph IDP["Staff identity"]
    SSO["Google SSO, phishing-resistant MFA"]
    BG["Break-glass hardware keys"]
  end
  subgraph CF["Cloudflare"]
    WAF["WAF, rate limits"]
    ACC["Access: SSO per staff app"]
  end
  subgraph GH["GitHub"]
    REPO["Protected branches, push protection"]-->CI["Actions: tests, scan gates"]
    CI-->GO["GitOps PR: image digest"]
  end
  subgraph PROD["AWS production account"]
    IC["Identity Center: short-lived roles"]
    ECR["ECR: immutable tags"]
    subgraph VPC["Private VPC: no public ingress"]
      TUN["Tunnel connectors x2"]-->EKS["EKS: default-deny network policy"]
      ARGO["Argo CD: team AppProjects"]-->|sync|EKS
      EKS-->RDS[("RDS: KMS, TLS")]
    end
    EKS-->|per-service role|SM["Secrets Manager, KMS, rotation"]
    EKS-->S3[("S3: KMS, no public access")]
  end
  subgraph SEC["AWS log-archive account"]
    LOG["CloudTrail, EKS audit, flow logs: Object Lock"]-->DET["GuardDuty, alert rules"]
  end
  WAF-->TUN
  WAF-->BLOG["Blog: isolated account, tunnel-only"]
  SSO-->ACC-->|staff apps|TUN
  SSO-->IC-->|RBAC|EKS
  BG-->|emergency|IC
  SSO-->REPO
  CI-->|OIDC push|ECR-->|digest|EKS
  GO-->|pull|ARGO
  PROD-.->LOG
  DET-->PAGE["On-call pager"]
  IDP-.->CP["Compliance platform: read-only APIs"]
  GH-.->CP
  PROD-.->CP
  PAGE-.->|tickets|CP-->AUD([Auditor])
```

## 2. Top five risks today

Evidence: `file:line` in package folders P1–P4.

1. **Customer data is leaving now.** The leaked `svc-report-export` key was abused within eight minutes (P2 `cloudtrail.jsonl:13`); a second, attacker-minted key (`:26`) downloads the user export nightly (`:36`, `:40`). The alert sat unread for 45 hours. *Control:* block that user outside the job's NAT, move the job to an instance role, delete both keys, forbid IAM user keys by SCP. Counsel owns the 72-hour notification decision.
2. **The blog is compromised and origins bypass Cloudflare.** A webshell runs commands and printed AWS keys (P1 `http-requests.jsonl:5`, `:397`). SSH and the ALB face the internet; admin-tool has local accounts without MFA (`network/CURRENT.md:12–23`). *Control:* rebuild the blog isolated, rotate what it held, tunnel-only origins, SSO before every staff tool.
3. **The API is injectable with its WAF off.** Rule 2 skips managed rules for `/api/` (P1 `zone.tf:42–53`); `UNION SELECT` probes reach the database (`http-requests.jsonl:277`) while the blog blocks the same attacker (`:1113`). Credential stuffing took four accounts (`:1002`). *Control:* parameterised queries, skip removed, per-account login throttling.
4. **CI is a route to production admin.** A never-rotated key with `ecr:*` and `secretsmanager:*` runs on every pull request (P3 `deploy.yml:5,14–16`, `gha-deploy-policy.json:4–5`). quote-service runs PR code under a `*:*` role (P4 `ci.yml:3,16`, `infra/main.tf:127`) and ships next week with request-body code execution, reproduced locally (`app.py:87`). *Control:* OIDC roles per repository and environment, no credentials on PRs, AppProjects, blocking scans. That release is blocked.
5. **Secrets and admin access are manual.** A live payment key is in git (P3 `apps/payments/values.yaml:9`); secrets travel by chat into a note every engineer can open, applied from a laptop with cluster-admin, never rotated (`docs/secrets-runbook.md:6–16`). *Control:* Secrets Manager with External Secrets, per-service roles, scheduled rotation, SSO-only short-lived access.

## 3. Plan

| Months | Ships | Who | Evidence |
|---|---|---|---|
| 0–2 | Intrusions closed; central logs, GuardDuty, paging alerts; CI on OIDC, static keys deleted, blocking scans; MFA, Identity Center, break-glass drill; compliance integrations, risk register, policies | me | Incident record, fired test alerts, credential report without user keys, enrolment export, drill record, daily control tests |
| 0–2 | Tunnel and Access live, public ingress closed, WAF skip removed | with platform | Refused direct-origin test |
| 0–2 | Breach notification decision; search injection fix | hand-off: counsel owns the legal duty, the API team its code | Signed decision, retested PR |
| 2–4 | Secrets standard: orders-api rotation, then 25 services in batches; AppProjects, production approval, default-deny network policies | with platform | Secret inventory, rotation logs, refused cross-team sync, PR-to-deploy trail |
| 2–4 | Access review, offboarding, restore test, incident tabletop | me | Signed review, restore time |
| 2–4 | Media token moves to a header in app v6 | hand-off: mobile team owns releases | Token-free request logs |
| 4–6 | Auditor readiness check; ISO scope, risk treatment, Statement of Applicability | me | Closed gap list, approved documents |
| 4–6 | Penetration test | hand-off: must be independent | Report, closed fixes |

**My first 30 days:** both `svc-report-export` keys deleted, the job on a role; blog rebuilt; CloudTrail and GuardDuty paging on-call; `gha-deploy` replaced by OIDC; push protection on, payment key rotated; Access before admin-tool, SSH closed; MFA enforced; quote-service fixes merged.

**Deliberately later:**

- SIEM: CloudTrail, GuardDuty and Athena cover today's volume; four people cannot tune one yet.
- Image signing with admission checks: digest pinning, immutable tags and OIDC-only push deliver most of the value.
- ISO internal audit and management review, months 7–10: the system must operate before it is audited.

Budget estimate: penetration test $15k, AWS logging and detection $10k, hardware keys $3k, paging $2k, reserve $10k. Scanners and Access (under 50 users) are free.

## 4. Developer friction

- **Blocking scans on every PR.** Only findings new in the diff fail, within three minutes; `scripts/check.sh` runs the same checks locally. A false positive is suppressed by fingerprint in the PR with a reason and expiry; security reviews it within a working day.
- **No standing production access.** Deploys need a reviewed GitOps PR and `kubectl` needs SSO. One login gives eight hours of read access, staging syncs automatically, production is one approval, a new secret is one templated PR. Break-glass is self-service, pages on-call, reviewed next day.
