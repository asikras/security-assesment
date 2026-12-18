# Part 1, Task 5: Network path through the WAF

## Problem

The ALB security group allows 443 from `0.0.0.0/0` (`network/alb-sg.tf`). Anyone can call the ALB's AWS hostname directly and skip the Cloudflare WAF and rate limits.

## Design: defense in depth on the ALB

```
User ──► Cloudflare (WAF, rate limits)
            │  ① comes from a Cloudflare IP
            │  ② presents our client cert (mTLS)
            │  ③ carries X-Origin-Verify: <secret>
            ▼
         AWS ALB ──► ingress-nginx ──► API pods

Direct to ALB ──► ✗ dropped by SG (①), TLS rejected (②), or 403 (③)
```

## The three controls

| # | Control | What it does | How |
|---|---|---|---|
| 1 | **IP allowlisting** | Only Cloudflare can open a connection to the ALB | ALB security group ingress = Cloudflare's official IPv4/IPv6 CIDRs. Terraform reads them from the `cloudflare_ip_ranges` data source, so the list syncs on every apply |
| 2 | **Mutual TLS (mTLS)** | Proves the request came from **our** Cloudflare zone, not any Cloudflare customer | Cloudflare Authenticated Origin Pulls with a **dedicated client certificate**. The ALB checks it against a trust store in **mTLS Verify** mode |
| 3 | **Secret header** | Last check before the app | A Cloudflare transform rule **overwrites** `X-Origin-Verify` with the secret on every request. The ALB listener rule forwards only when it matches; anything else gets **HTTP 403** |

Why all three: IPs alone are shared by every Cloudflare customer, and a header alone is one secret that can leak. An attacker needs our IP path **and** our cert **and** our secret.


