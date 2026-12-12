# terraform-cloudflare-tunnel-access

OpenTofu module that publishes private services through a Cloudflare Tunnel and protects them with
Cloudflare Access applications and policies. The module can also create the proxied DNS records.

The module creates one named Tunnel and Tunnel configuration. Each service entry adds an ordered
ingress rule and one Access application with its policies. A final `http_status:404` ingress rule
rejects unmatched requests. DNS records are created by default, with one record per hostname.

## Provider configuration

This module declares the Cloudflare provider requirement but does not configure the provider.
Configure `cloudflare` in the calling root module and provide its API token through the provider's
supported environment variable or caller-managed secret store. The module uses the caller's default
provider configuration and declares no provider aliases.

## Usage

This example creates path-specific ingress and Access rules, supplies OAuth dynamic client
registration, and delegates DNS writes to a separately scoped provider in the caller:

```hcl
module "tunnel_access" {
  source = "git::https://github.com/jpe-opentofu/terraform-cloudflare-tunnel-access.git?ref=v0"

  account_id         = var.account_id
  zone_id            = var.zone_id
  tunnel_name        = "private-services"
  create_dns_records = false

  services = {
    api = {
      hostname                        = "app.example.com"
      path                            = "/api"
      access_application_include_path = true
      origin_service                  = "http://192.0.2.10:8080"
      oauth_configuration = {
        enabled = true
        dynamic_client_registration = {
          enabled      = true
          allowed_uris = ["https://example.com/oauth/callback"]
        }
      }
      policies = {
        operators = {
          name = "Application operators"
          include = {
            groups = ["example-operators"]
          }
        }
      }
    }
    home = {
      hostname       = "app.example.com"
      origin_service = "http://192.0.2.11:8080"
      policies = {
        operators = {
          name = "Application operators"
          include = {
            groups = ["example-operators"]
          }
        }
      }
    }
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_tunnel_api_token
}

provider "cloudflare" {
  alias     = "dns"
  api_token = var.cloudflare_dns_api_token
}

resource "cloudflare_dns_record" "app" {
  provider = cloudflare.dns
  for_each = toset(["app.example.com"])

  zone_id = var.zone_id
  name    = each.value
  type    = "CNAME"
  content = module.tunnel_access.dns_record_target
  proxied = true
  ttl     = 1
}
```

`create_dns_records` defaults to `true`. Set it to `false` when the caller manages DNS with another
provider configuration; `dns_record_target` exposes the tunnel CNAME target. The `hostnames` output
continues to list every service hostname, including services that share a hostname.

A service's optional `path` is a literal path prefix. The module anchors it for Tunnel matching and
orders longer prefixes before shorter prefixes and hostname-wide rules. Hostname and path pairs must
be unique. By default an Access application covers the hostname, matching the existing behavior. Set
`access_application_include_path = true` to make that service's Access application cover the
hostname plus its path prefix, as in the example. `oauth_configuration` is optional and is passed to
the Access application when supplied.

Use `TF_VAR_account_id` and `TF_VAR_zone_id`, or pass those values through a caller-managed variable
file. If you supply `tunnel_secret`, keep it in a secret store or environment variable; the module
marks it sensitive. When omitted, Cloudflare generates the tunnel secret.

The tunnel token output is sensitive. Deliver it to a Cloudflare Tunnel connector using a secret
store; do not place it in logs or committed configuration.

### Policy includes and decisions

A policy's `decision` is `allow` (the default), `deny` or `bypass`. Its `include` block takes any
mix of `emails`, `email_domains`, `groups` and `github_organizations`, or `everyone = true`. A GitHub
organization include needs the ID of the Access identity provider that authenticates it:

```hcl
policies = {
  members = {
    name = "Organization members"
    include = {
      github_organizations = [{
        name                 = "example-org"
        identity_provider_id = var.github_identity_provider_id
      }]
    }
  }
  login = {
    name     = "Application login"
    decision = "bypass"
    include  = { everyone = true }
  }
}
```

### Access on the tunnel and application settings

Set `access_on_ingress = { team_name = "example-team" }` on a service to make the tunnel require a
valid Access token for it: the module fills in its own application's audience, which a caller cannot
know in advance. `access_application` sets the application's `name`, `session_duration`,
`auto_redirect_to_identity`, `allowed_idps` and `app_launcher_visible`; each one left unset keeps
the provider's default.

See [examples/basic](examples/basic) for the smallest service definition and
[examples/complete](examples/complete) for policy and origin-request options.

<!-- BEGIN_TF_DOCS -->
## Requirements

The following requirements are needed by this module:

- terraform (>= 1.6.0)

- cloudflare (>= 5.30.0)

## Providers

The following providers are used by this module:

- cloudflare (>= 5.30.0)

## Modules

No modules.

## Required Inputs

The following input variables are required:

### account\_id

Description: Cloudflare account ID that owns the tunnel and Access policies.

Type: `string`

### services

Description: Private services to publish. Map keys are stable service identifiers.

Type:

```hcl
map(object({
    hostname                        = string
    origin_service                  = string
    path                            = optional(string)
    access_application_include_path = optional(bool, false)
    oauth_configuration = optional(object({
      enabled = bool
      dynamic_client_registration = optional(object({
        enabled      = bool
        allowed_uris = list(string)
      }))
    }))
    access_on_ingress = optional(object({
      team_name = string
      required  = optional(bool, true)
    }))
    access_application = optional(object({
      name                      = optional(string)
      session_duration          = optional(string)
      auto_redirect_to_identity = optional(bool)
      allowed_idps              = optional(list(string))
      app_launcher_visible      = optional(bool)
    }), {})
    origin_request = optional(object({
      access = optional(object({
        aud_tag   = list(string)
        required  = optional(bool)
        team_name = string
      }))
      ca_pool                  = optional(string)
      connect_timeout          = optional(number)
      disable_chunked_encoding = optional(bool)
      http2_origin             = optional(bool)
      http_host_header         = optional(string)
      keep_alive_connections   = optional(number)
      keep_alive_timeout       = optional(number)
      match_sn_ito_host        = optional(bool)
      no_happy_eyeballs        = optional(bool)
      no_tls_verify            = optional(bool)
      origin_server_name       = optional(string)
      proxy_type               = optional(string)
      tcp_keep_alive           = optional(number)
      tls_timeout              = optional(number)
    }), {})
    policies = map(object({
      name             = string
      decision         = optional(string, "allow")
      session_duration = optional(string, "24h")
      include = object({
        everyone      = optional(bool, false)
        emails        = optional(set(string), [])
        email_domains = optional(set(string), [])
        groups        = optional(set(string), [])
        github_organizations = optional(set(object({
          name                 = string
          identity_provider_id = string
        })), [])
      })
    }))
  }))
```

### tunnel\_name

Description: Name assigned to the Cloudflare Tunnel.

Type: `string`

### zone\_id

Description: Cloudflare zone ID where service DNS records will be created.

Type: `string`

## Optional Inputs

The following input variables are optional (have default values):

### create\_dns\_records

Description: Whether this module creates the proxied DNS records. Set false to create them with a separately scoped provider in the caller.

Type: `bool`

Default: `true`

### tunnel\_secret

Description: Optional base64-encoded Cloudflare Tunnel secret. When omitted, Cloudflare generates the secret.

Type: `string`

Default: `null`

## Outputs

The following outputs are exported:

### access\_application\_ids

Description: Cloudflare Access application IDs, keyed by service key.

### dns\_record\_target

Description: CNAME target for DNS records pointing to this Tunnel.

### hostnames

Description: Service hostnames routed through the tunnel, keyed by service key.

### tunnel\_id

Description: ID of the Cloudflare Tunnel.

### tunnel\_token

Description: Sensitive connector token for the Cloudflare Tunnel.
<!-- END_TF_DOCS -->
