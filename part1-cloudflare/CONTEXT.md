# Part 1: zone `learnapp.example`

## What runs behind the zone

| Hostname / path | What it is | Origin |
|---|---|---|
| `api.learnapp.example/api/v1/*`, `/api/v2/*` | Public JSON API used by the mobile apps and the web app | Kubernetes ingress (AWS) |
| `app.learnapp.example` | Web app (single-page app) | Static hosting |
| `www.learnapp.example/blog/*` | WordPress marketing blog (PHP 8.1, plugins updated "now and then") | One EC2 VM |

## Cloudflare plan limits (Pro)

- **Custom WAF rules:** max **20**. **18 are in use** (see `zone.tf`).
- **Rate limiting rules:** max **2**. **1 is in use**. Counting characteristic on this plan: **IP only** (counted per IP per Cloudflare data center, `cf.colo.id` is required); period is one of 10, 15, 20, 30, 40, 45 or 60 seconds. Rate limiting expressions on this plan can only use host, URI/path, full URI, query and verified-bot fields. They cannot use **method**, **source IP** or **user agent**.
- **Cloudflare Managed Ruleset**: enabled at zone level.
- Rule expressions can use: `http.*` fields, `ip.src`, `ip.src.asnum`, `ip.src.country`, `cf.client.bot` (verified bots). Bot Management fields (bot score, JA3/JA4) are not available on this plan.
- Rule actions available: `block`, `managed_challenge`, `js_challenge`, `challenge`, `skip`. The `log` action is Enterprise-only.
- The log file in this folder was exported from the zone's HTTP request logs for this exercise.

## Traffic notes (do not break these)

- Mobile apps send `User-Agent: LearnApp/<version> (iOS ...)` or `LearnApp/<version> (Android ...) okhttp/4.x`.
- Exception: the Android app's background media downloader (used for `/api/v1/media/download`) sends a plain `okhttp/4.x` User-Agent. Known issue; the app team plans to fix it in app v6 (about 3 months away).
- About 35% of daily active users are in Germany (DE), then France, Spain, Italy and Poland.
- Normal login traffic is about 2 to 6 requests per minute per IP. Some schools put 40+ students behind one NAT IP during class hours (06:00 to 10:00 UTC).
- The marketing team logs in to WordPress from an office IP range `192.0.2.0/28` and from home.
- `GET /api/v1/media/download?access_token=...` is how the apps download lesson media. The token is a short JWT the API issues.

## The log file

`http-requests.jsonl` is a **sample of edge request logs for 7 days** (7 to 13 Jul 2026, UTC), one JSON object per line, including requests that were allowed. Fields:

| Field | Meaning |
|---|---|
| `ts` | Time (UTC) |
| `clientIP`, `clientASN`, `clientCountry` | Client |
| `method`, `host`, `path`, `query` | Request |
| `userAgent` | User-Agent header |
| `status` | Status returned to the client |
| `securityAction` | `allow`, `block`, `managed_challenge`, `skip` (a skip rule matched), `rate_limit` |
| `securityRule` | Description of the rule that acted, if any |
| `responseNote` | Short summary of the response body where relevant (added by us for the exercise) |

Simplifications for the exercise: `securityAction = skip` is shown only where the skip mattered for that request; managed-ruleset blocks show only the ruleset name.

Use any tool you like (`jq`, Python, a spreadsheet, DuckDB…). Show the queries you ran.
