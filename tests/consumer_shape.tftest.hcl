# Mirrors the input shape of a stack that publishes several routes through one
# tunnel: rows share a hostname on path prefixes, DNS is written by the caller
# with its own credential, organization members sign in through a GitHub
# identity provider, and app-login rows bypass Access. Example values only.
mock_provider "cloudflare" {}

variables {
  account_id         = "example-account-id"
  zone_id            = "example-zone-id"
  tunnel_name        = "example-public-ingress"
  create_dns_records = false
  services = {
    "app.example.com" = {
      hostname       = "app.example.com"
      origin_service = "http://127.0.0.1:8080"
      origin_request = {
        no_tls_verify = true
      }
      access_on_ingress = {
        team_name = "example-team"
      }
      access_application = {
        name                      = "Example app"
        session_duration          = "24h"
        auto_redirect_to_identity = true
        allowed_idps              = ["example-idp-id"]
        app_launcher_visible      = false
      }
      oauth_configuration = {
        enabled = true
        dynamic_client_registration = {
          enabled      = true
          allowed_uris = ["https://client.example.com/callback"]
        }
      }
      policies = {
        org = {
          name     = "example-org-members"
          decision = "allow"
          include = {
            github_organizations = [{ name = "example-org", identity_provider_id = "example-idp-id" }]
          }
        }
      }
    }
    "app.example.com/api" = {
      hostname                        = "app.example.com"
      path                            = "/api"
      access_application_include_path = true
      origin_service                  = "http://127.0.0.1:8080"
      access_application = {
        name                 = "Example app API (app login only)"
        app_launcher_visible = false
      }
      policies = {
        app_login = {
          name     = "example-app-login-only"
          decision = "bypass"
          include  = { everyone = true }
        }
      }
    }
    "docs.example.com" = {
      hostname       = "docs.example.com"
      origin_service = "http://127.0.0.1:8080"
      access_on_ingress = {
        team_name = "example-team"
      }
      policies = {
        org = {
          name     = "example-org-members"
          decision = "allow"
          include = {
            github_organizations = [{ name = "example-org", identity_provider_id = "example-idp-id" }]
          }
        }
      }
    }
  }
}

run "consumer_shape_creates_matching_resources" {
  command = apply

  assert {
    condition = (
      length(cloudflare_dns_record.this) == 0 &&
      length(cloudflare_zero_trust_access_application.this) == 3 &&
      length(cloudflare_zero_trust_access_policy.this) == 3 &&
      output.dns_record_target == "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
    )
    error_message = "The caller writes DNS; the module creates one Access application per row and exposes the CNAME target."
  }

  assert {
    condition = (
      length(cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress) == 4 &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[0].hostname == "app.example.com" &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[0].path == "^/api" &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[3].service == "http_status:404"
    )
    error_message = "Path rules must come before host rules, and the catch-all must stay last."
  }

  assert {
    condition = (
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].origin_request.access.team_name == "example-team" &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].origin_request.access.required &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].origin_request.no_tls_verify &&
      cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].origin_request.access.aud_tag == tolist([cloudflare_zero_trust_access_application.this["app.example.com"].aud]) &&
      try(cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[0].origin_request.access, null) == null
    )
    error_message = "Rows protected by Access must require the application's audience on the tunnel; app-login rows must not."
  }

  assert {
    condition = (
      cloudflare_zero_trust_access_application.this["app.example.com/api"].domain == "app.example.com/api" &&
      cloudflare_zero_trust_access_application.this["app.example.com"].name == "Example app" &&
      cloudflare_zero_trust_access_application.this["app.example.com"].auto_redirect_to_identity &&
      cloudflare_zero_trust_access_application.this["app.example.com"].allowed_idps == toset(["example-idp-id"]) &&
      !cloudflare_zero_trust_access_application.this["app.example.com"].app_launcher_visible &&
      cloudflare_zero_trust_access_application.this["app.example.com"].oauth_configuration.dynamic_client_registration.allowed_uris == tolist(["https://client.example.com/callback"]) &&
      cloudflare_zero_trust_access_application.this["app.example.com/api"].oauth_configuration == null
    )
    error_message = "Access applications must carry their path domain, settings and OAuth registration as given."
  }

  assert {
    condition = (
      cloudflare_zero_trust_access_policy.this[jsonencode(["app.example.com/api", "app_login"])].decision == "bypass" &&
      anytrue([for i in cloudflare_zero_trust_access_policy.this[jsonencode(["app.example.com/api", "app_login"])].include : i.everyone != null]) &&
      anytrue([for i in cloudflare_zero_trust_access_policy.this[jsonencode(["docs.example.com", "org"])].include : try(i.github_organization.identity_provider_id, "") == "example-idp-id"])
    )
    error_message = "Bypass rows must admit everyone and organization rows must use the GitHub identity provider."
  }
}
