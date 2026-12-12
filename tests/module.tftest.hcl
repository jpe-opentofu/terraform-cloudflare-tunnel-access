mock_provider "cloudflare" {}

run "tunnel_config_has_catch_all" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name = "Example operators"
            include = {
              groups = ["example-group"]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].service == "http_status:404"
    error_message = "The last ingress rule must reject unmatched requests."
  }
}

run "dns_record_targets_tunnel" {
  # IDs are known only after apply; the mock provider supplies them.
  command = apply

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name = "Example operators"
            include = {
              groups = ["example-group"]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = cloudflare_dns_record.this["application"].content == "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
    error_message = "Each DNS record must point to the Tunnel's Cloudflare target."
  }
}

run "access_application_attaches_policy" {
  # IDs are known only after apply; the mock provider supplies them.
  command = apply

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name = "Example operators"
            include = {
              emails = ["operator@example.com"]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = cloudflare_zero_trust_access_application.this["application"].policies[0].id == cloudflare_zero_trust_access_policy.this[jsonencode(["application", "operators"])].id && cloudflare_zero_trust_access_application.this["application"].policies[0].precedence == 1
    error_message = "The Access application must attach its keyed policy at precedence one."
  }
}

run "policy_requires_an_include_rule" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name    = "Example operators"
            include = {}
          }
        }
      }
    }
  }

  expect_failures = [var.services]
}

run "github_organization_include" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          members = {
            name = "Organization members"
            include = {
              github_organizations = [{
                name                 = "example-org"
                identity_provider_id = "example-idp-id"
              }]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = anytrue([for rule in cloudflare_zero_trust_access_policy.this[jsonencode(["application", "members"])].include : try(rule.github_organization.name == "example-org" && rule.github_organization.identity_provider_id == "example-idp-id", false)])
    error_message = "A GitHub organization include must carry the organization name and identity provider ID."
  }
}

run "bypass_everyone" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          login = {
            name     = "Application login"
            decision = "bypass"
            include = {
              everyone = true
            }
          }
        }
      }
    }
  }

  assert {
    condition     = cloudflare_zero_trust_access_policy.this[jsonencode(["application", "login"])].decision == "bypass" && anytrue([for rule in cloudflare_zero_trust_access_policy.this[jsonencode(["application", "login"])].include : try(rule.everyone != null, false)])
    error_message = "A bypass policy can include everyone."
  }
}
