# Cloudflare config for zone learnapp.example (fictional).
# Plan: Pro. Max 20 custom WAF rules (18 used), max 2 rate limiting rules (2 used, IP counting only).

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.52"
    }
  }
}

variable "zone_id" {
  type        = string
  description = "Cloudflare zone id of learnapp.example"
  default     = "0123456789abcdef0123456789abcdef"
}

resource "cloudflare_ruleset" "custom_waf" {
  zone_id     = var.zone_id
  name        = "learnapp custom WAF"
  description = "Custom firewall rules"
  kind        = "zone"
  phase       = "http_request_firewall_custom"

  # 1
  rules {
    description = "Allow office IPs to WordPress admin"
    expression  = "(http.request.uri.path contains \"/blog/wp-admin\" and ip.src in {192.0.2.0/28})"
    action      = "skip"
    action_parameters {
      ruleset = "current"
    }
    logging {
      enabled = true
    }
    enabled = true
  }

  # 2
  rules {
    # F2: was all of /api/*, so SQLi on /api/v1/search reached the DB. Narrowed to the media download path,
    # whose JWT query string is the likely false-positive source. Everything else gets the Managed Ruleset back.
    description = "Skip WAF for API media download"
    expression  = "(http.request.uri.path eq \"/api/v1/media/download\")"
    action      = "skip"
    action_parameters {
      phases = ["http_request_firewall_managed", "http_request_sbfm"]
    }
    logging {
      enabled = true
    }
    enabled = true
  }

  # 3
  rules {
    # F6: re-enabled. No legitimate xmlrpc request in 7 days of logs; office kept as the exception until marketing
    # names the plugin that needs it.
    description = "Block xmlrpc outside office"
    expression  = "(http.request.uri.path contains \"/xmlrpc.php\" and not ip.src in {192.0.2.0/28})"
    action      = "block"
    enabled     = true
  }

  # 4
  rules {
    # Plain okhttp/ allowed only on media download (Android downloader bug, fixed in app v6; remove exception then).
    # python- added for the voucher enumeration client (F4).
    description = "Block scripted clients: okhttp (except media download), curl, Go, python"
    expression  = "(starts_with(http.user_agent, \"okhttp/\") and http.request.uri.path ne \"/api/v1/media/download\") or (http.user_agent contains \"curl/\") or (http.user_agent contains \"Go-http-client\") or (starts_with(lower(http.user_agent), \"python-\"))"
    action      = "block"
    enabled     = true
  }

  # 5
  rules {
    description = "Block sanctioned countries"
    expression  = "(ip.src.country in {\"KP\" \"IR\" \"SY\" \"CU\"})"
    action      = "block"
    enabled     = true
  }

  # 6
  rules {
    description = "Challenge high threat score"
    expression  = "(cf.threat_score gt 30)"
    action      = "managed_challenge"
    enabled     = true
  }

  # 7
  rules {
    description = "Block dotfiles"
    expression  = "(http.request.uri.path contains \"/.env\") or (http.request.uri.path contains \"/.git\")"
    action      = "block"
    enabled     = true
  }

  # 8
  rules {
    description = "Block wp-config probes"
    expression  = "(http.request.uri.path contains \"wp-config\")"
    action      = "block"
    enabled     = true
  }

  # 9
  rules {
    description = "Allow verified bots"
    expression  = "(cf.client.bot)"
    action      = "skip"
    action_parameters {
      ruleset = "current"
    }
    enabled = true
  }

  # 10
  rules {
    description = "Block old IOC list 2025-09"
    expression  = "(ip.src in {198.18.0.10 198.18.0.11 198.18.0.12})"
    action      = "block"
    enabled     = true
  }

  # 11
  rules {
    description = "Block old IOC list 2025-12"
    expression  = "(ip.src in {198.18.1.20 198.18.1.21})"
    action      = "block"
    enabled     = true
  }

  # 12
  rules {
    description = "Block old IOC list 2026-03"
    expression  = "(ip.src in {198.18.2.30})"
    action      = "block"
    enabled     = true
  }

  # 13
  rules {
    # F5: GET-only let the bot POST credentials directly. All methods now; a browser that solved the challenge on GET
    # carries cf_clearance on the POST.
    description = "Challenge wp-login outside office"
    expression  = "(http.request.uri.path contains \"/wp-login.php\" and not ip.src in {192.0.2.0/28})"
    action      = "managed_challenge"
    enabled     = true
  }

  # 14
  rules {
    description = "Block WebDAV methods"
    expression  = "(http.request.method in {\"PROPFIND\" \"MKCOL\" \"COPY\" \"MOVE\"})"
    action      = "block"
    enabled     = true
  }

  # 15
  rules {
    description = "Block legacy API v0"
    expression  = "(starts_with(http.request.uri.path, \"/api/v0/\"))"
    action      = "block"
    enabled     = true
  }

  # 16
  rules {
    description = "Block empty user agent"
    expression  = "(http.user_agent eq \"\")"
    action      = "block"
    enabled     = true
  }

  # 17
  rules {
    # Repurposed (was disabled ASN 64999 scraper). ASNs seen only in attack traffic 2026-07-07..13, zero legitimate
    # requests: 64500 WP brute force, 64501 credential stuffing, 64502 SQLi, 64503 vouchers, 64504 webshell.
    description = "Block threat actor ASNs 2026-07"
    expression  = "(ip.src.asnum in {64500 64501 64502 64503 64504})"
    action      = "block"
    enabled     = true
  }

  # 18
  rules {
    # F1: also blocks PHP under wp-content/uploads (WordPress never executes PHP there; cache.php webshell).
    description = "Block PHP outside WordPress and in uploads"
    expression  = "(http.request.uri.path contains \".php\" and not starts_with(http.request.uri.path, \"/blog/\")) or (starts_with(lower(http.request.uri.path), \"/blog/wp-content/uploads/\") and lower(http.request.uri.path) contains \".php\")"
    action      = "block"
    enabled     = true
  }
}

resource "cloudflare_ruleset" "rate_limit" {
  zone_id     = var.zone_id
  name        = "learnapp rate limits"
  description = "Rate limiting rules"
  kind        = "zone"
  phase       = "http_ratelimit"

  # Raised 30 -> 60: a school NAT did 44 successful logins in 55 s and got 14x 429. Normal users do 2-6/min.
  rules {
    description = "Login rate limit"
    expression  = "(starts_with(http.request.uri.path, \"/api/v1/auth/\"))"
    action      = "block"
    ratelimit {
      characteristics     = ["ip.src", "cf.colo.id"]
      period              = 60
      requests_per_period = 60
      mitigation_timeout  = 600
    }
    enabled = true
  }

  # F4 / task 3: voucher check had no limit (640 guesses, 130 valid codes). A real user checks a code a few times;
  # 10/min leaves room for a small class behind one NAT. 10-min timeout caps a guesser at ~1.4k checks/IP/day.
  rules {
    description = "Voucher check rate limit"
    expression  = "(starts_with(http.request.uri.path, \"/api/v2/vouchers/\"))"
    action      = "block"
    ratelimit {
      characteristics     = ["ip.src", "cf.colo.id"]
      period              = 60
      requests_per_period = 10
      mitigation_timeout  = 600
    }
    enabled = true
  }
}
