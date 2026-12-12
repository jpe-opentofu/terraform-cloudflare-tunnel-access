variable "account_id" {
  description = "Cloudflare account ID that owns the tunnel and Access policies."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.account_id) != ""
    error_message = "account_id must not be empty."
  }
}

variable "zone_id" {
  description = "Cloudflare zone ID where service DNS records will be created."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.zone_id) != ""
    error_message = "zone_id must not be empty."
  }
}

variable "create_dns_records" {
  description = "Whether this module creates the proxied DNS records. Set false to create them with a separately scoped provider in the caller."
  type        = bool
  default     = true
  nullable    = false
}

variable "tunnel_name" {
  description = "Name assigned to the Cloudflare Tunnel."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.tunnel_name) != ""
    error_message = "tunnel_name must not be empty."
  }
}

variable "tunnel_secret" {
  description = "Optional base64-encoded Cloudflare Tunnel secret. When omitted, Cloudflare generates the secret."
  type        = string
  default     = null
  sensitive   = true
  nullable    = true
}

variable "services" {
  description = "Private services to publish. Map keys are stable service identifiers."
  nullable    = false
  type = map(object({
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

  validation {
    condition     = length(var.services) > 0
    error_message = "services must contain at least one service."
  }

  validation {
    condition = length(distinct([
      for service in values(var.services) : jsonencode([lower(service.hostname), service.path])
    ])) == length(var.services)
    error_message = "Each service must use a unique hostname and path combination."
  }

  validation {
    condition = alltrue([
      for service in values(var.services) :
      can(regex("^[A-Za-z0-9.-]+$", service.hostname)) &&
      can(regex("^[A-Za-z][A-Za-z0-9+.-]*://", service.origin_service))
    ])
    error_message = "Each service hostname must be a DNS name and origin_service must be a URL with a scheme."
  }

  validation {
    condition = alltrue([
      for service in values(var.services) :
      !service.access_application_include_path || service.path != null
    ])
    error_message = "access_application_include_path requires a path."
  }

  validation {
    condition = alltrue([
      for service in values(var.services) : length(service.policies) > 0
    ])
    error_message = "Each service must define at least one Access policy."
  }

  validation {
    condition = alltrue(flatten([
      for service in values(var.services) : [
        for policy in values(service.policies) :
        contains(["allow", "deny", "bypass"], policy.decision) &&
        (policy.include.everyone || (length(policy.include.emails) + length(policy.include.email_domains) + length(policy.include.groups) + length(policy.include.github_organizations)) > 0)
      ]
    ]))
    error_message = "Each Access policy must use an allow, deny or bypass decision and include everyone or at least one email, email domain, group, or GitHub organization."
  }
}
