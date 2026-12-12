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

run "caller_managed_dns_records" {
  command = apply

  variables {
    account_id         = "example-account-id"
    zone_id            = "example-zone-id"
    tunnel_name        = "test-tunnel"
    create_dns_records = false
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
    condition     = length(cloudflare_dns_record.this) == 0 && output.dns_record_target == "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
    error_message = "Disabling module DNS creation must leave DNS to the caller and expose the Tunnel target."
  }
}

run "shared_hostname_path_ingress_and_dns" {
  command = apply

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      api = {
        hostname                        = "app.example.com"
        origin_service                  = "http://192.0.2.10:8080"
        path                            = "/api"
        access_application_include_path = true
        policies = {
          operators = {
            name = "Example operators"
            include = {
              groups = ["example-group"]
            }
          }
        }
      }
      api_v2 = {
        hostname                        = "app.example.com"
        origin_service                  = "http://192.0.2.11:8080"
        path                            = "/api/v2"
        access_application_include_path = true
        policies = {
          operators = {
            name = "Example operators"
            include = {
              groups = ["example-group"]
            }
          }
        }
      }
      site = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.12:8080"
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
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[0].path == "^/api/v2" && cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[1].path == "^/api" && cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[2].path == null && cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[3].service == "http_status:404"
    error_message = "Longer path prefixes must precede shorter and hostname-wide rules, with a final 404 rule."
  }

  assert {
    condition     = length(cloudflare_dns_record.this) == 1 && length(output.hostnames) == 3 && cloudflare_zero_trust_access_application.this["api_v2"].domain == "app.example.com/api/v2"
    error_message = "Shared hostnames must create one DNS record while preserving each service hostname and path-scoped Access application."
  }
}

run "oauth_dynamic_client_registration" {
  command = apply

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      application = {
        hostname       = "app.example.com"
        origin_service = "http://192.0.2.10:8080"
        oauth_configuration = {
          enabled = true
          dynamic_client_registration = {
            enabled      = true
            allowed_uris = ["https://example.com/oauth/callback"]
          }
        }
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
    condition     = cloudflare_zero_trust_access_application.this["application"].oauth_configuration.enabled && cloudflare_zero_trust_access_application.this["application"].oauth_configuration.dynamic_client_registration.enabled && cloudflare_zero_trust_access_application.this["application"].oauth_configuration.dynamic_client_registration.allowed_uris[0] == "https://example.com/oauth/callback"
    error_message = "The per-service OAuth configuration must reach the Access application."
  }
}

run "single_hostname_service_keeps_dns_service_key" {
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
    condition     = contains(keys(cloudflare_dns_record.this), "application") && cloudflare_dns_record.this["application"].name == "app.example.com"
    error_message = "A single-service hostname must keep the existing cloudflare_dns_record.this service-key address."
  }
}

run "path_prefix_is_matched_literally" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      versioned = {
        hostname       = "app.example.com"
        path           = "/v1.0+beta"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name    = "Example operators"
            include = { groups = ["example-group"] }
          }
        }
      }
    }
  }

  assert {
    condition     = cloudflare_zero_trust_tunnel_cloudflared_config.this.config.ingress[0].path == "^/v1\\.0\\+beta"
    error_message = "Regular-expression characters in a path prefix must be escaped so the prefix matches literally."
  }
}

run "shared_hostname_dns_record_is_case_insensitive_and_keyed_by_first_service" {
  command = plan

  variables {
    account_id  = "example-account-id"
    zone_id     = "example-zone-id"
    tunnel_name = "test-tunnel"
    services = {
      b_api = {
        hostname       = "app.example.com"
        path           = "/api"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name    = "Example operators"
            include = { groups = ["example-group"] }
          }
        }
      }
      a_site = {
        hostname       = "App.Example.com"
        origin_service = "http://192.0.2.10:8080"
        policies = {
          operators = {
            name    = "Example operators"
            include = { groups = ["example-group"] }
          }
        }
      }
    }
  }

  assert {
    condition     = keys(cloudflare_dns_record.this) == ["a_site"]
    error_message = "Hostnames differing only in case must share one DNS record, keyed by the first service key in sorted order."
  }
}
