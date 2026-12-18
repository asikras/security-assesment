# Part 1, task 5: how traffic reaches `learnapp.example` today

This is the current network path, as written down by the platform team last month. Treat it as a handoff: it may be incomplete.

```
                         +-----------------------------+
 Customers (app, web) -->| Cloudflare (proxied, WAF)   |--+
                         +-----------------------------+  |
                                                          v
                                   +----------------------------------------+
 Anyone on the internet ---------->| AWS ALB  k8s-public-ingress            |
 (straight to the ALB's AWS        | SG alb-public: 443 from 0.0.0.0/0      |
  hostname, no Cloudflare)         +----------------------------------------+
                                        |                        |
                                        v                        v
                              ingress-nginx (public)    admin.learnapp.example
                              -> api pods (EKS)         -> admin-tool (its own login
                                                           form, local accounts, no MFA)

 Marketing blog:
 Customers --> Cloudflare --> www.learnapp.example/blog/* --> EC2 "wp-blog"
                              (origin = EC2 public IP 198.51.100.40)
                              SG wp-blog: 80, 443 from 0.0.0.0/0; 22 from 0.0.0.0/0

 Staff:   laptops (office 192.0.2.0/28 or home) --> admin.learnapp.example (same public ALB)
```

## Facts

- DNS is on Cloudflare. `api`, `app`, `www` and `admin` are **proxied** (orange cloud).
- The ALB security group allows 443 from anywhere. TLS between Cloudflare and the ALB uses an ACM certificate for `*.learnapp.example`; the ALB serves that certificate to any client, so internet-wide scanners can link its addresses to the domain. Cloudflare SSL mode is **Full** (not Full (strict)).
- Production builds of the mobile app call `api.learnapp.example`. Internal QA builds call the ALB's AWS hostname directly, because the mobile team wanted to "test without Cloudflare". The ALB access logs would show who still connects directly.
- The WordPress VM has a public IP and serves HTTP/HTTPS to anyone. SSH is open to the world "because marketing's agency needs it sometimes".
- `admin-tool` is used by ~12 support staff, often from home. They have Google Workspace accounts.
- The Cloudflare zone is on the **Pro plan**. You may use any feature of the Cloudflare Pro plan and of the free Zero Trust tier.
- Constraints: no customer downtime; the mobile app cannot be changed in less than 3 months; 3 platform engineers.

`alb-sg.tf` (in this folder) is the current security-group code (AWS provider ~> 5.0).
