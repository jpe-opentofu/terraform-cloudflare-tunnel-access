locals {
  access_policies = {
    for policy in flatten([
      for service_key, service in var.services : [
        for policy_key, policy in service.policies : {
          key         = jsonencode([service_key, policy_key])
          service_key = service_key
          policy_key  = policy_key
          policy      = policy
        }
      ]
    ]) : policy.key => policy
  }

  services_by_hostname = {
    for service_key, service in var.services : lower(service.hostname) => {
      service_key = service_key
      hostname    = service.hostname
    }...
  }

  # Preserve service-key addresses unless multiple services share a hostname.
  dns_records = merge(
    {
      for service_key, service in var.services : service_key => {
        hostname = service.hostname
      }
      if length(local.services_by_hostname[lower(service.hostname)]) == 1
    },
    {
      for services in values(local.services_by_hostname) : services[0].service_key => {
        hostname = services[0].hostname
      }
      if length(services) > 1
    }
  )

  # Sort path rules by descending prefix length, then service key for stable ties.
  path_service_order = {
    for service_key, service in var.services :
    format("%09d|%s", 999999999 - length(service.path), jsonencode(service_key)) => service_key
    if service.path != null
  }

  ingress_service_keys = concat(
    [for order_key in sort(keys(local.path_service_order)) : local.path_service_order[order_key]],
    [for service_key, service in var.services : service_key if service.path == null]
  )
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "this" {
  account_id    = var.account_id
  name          = var.tunnel_name
  config_src    = "cloudflare"
  tunnel_secret = var.tunnel_secret
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id

  config = {
    ingress = concat(
      [
        for service_key in local.ingress_service_keys : {
          hostname = var.services[service_key].hostname
          path     = var.services[service_key].path == null ? null : "^${replace(var.services[service_key].path, "/([.^$|?*+()\\[\\]{}\\\\])/", "\\$1")}"
          service  = var.services[service_key].origin_service
          origin_request = var.services[service_key].access_on_ingress == null ? var.services[service_key].origin_request : merge(var.services[service_key].origin_request, {
            access = {
              aud_tag   = [cloudflare_zero_trust_access_application.this[service_key].aud]
              required  = var.services[service_key].access_on_ingress.required
              team_name = var.services[service_key].access_on_ingress.team_name
            }
          })
        }
      ],
      [{ service = "http_status:404" }]
    )
  }

  depends_on = [cloudflare_zero_trust_access_application.this]
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "this" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

resource "cloudflare_dns_record" "this" {
  for_each = var.create_dns_records ? local.dns_records : {}

  zone_id = var.zone_id
  name    = each.value.hostname
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1

  depends_on = [cloudflare_zero_trust_access_application.this]
}

resource "cloudflare_zero_trust_access_policy" "this" {
  for_each = local.access_policies

  account_id       = var.account_id
  name             = each.value.policy.name
  decision         = each.value.policy.decision
  session_duration = each.value.policy.session_duration

  include = concat(
    [for email in each.value.policy.include.emails : { email = { email = email } }],
    [for domain in each.value.policy.include.email_domains : { email_domain = { domain = domain } }],
    [for group_id in each.value.policy.include.groups : { group = { id = group_id } }],
    [for org in each.value.policy.include.github_organizations : {
      github_organization = {
        name                 = org.name
        identity_provider_id = org.identity_provider_id
      }
    }],
    each.value.policy.include.everyone ? [{ everyone = {} }] : []
  )
}

resource "cloudflare_zero_trust_access_application" "this" {
  for_each = var.services

  account_id = var.account_id
  domain     = each.value.access_application_include_path ? "${each.value.hostname}${each.value.path}" : each.value.hostname
  name       = coalesce(each.value.access_application.name, "${var.tunnel_name}-${each.key}")
  type       = "self_hosted"

  session_duration          = each.value.access_application.session_duration
  auto_redirect_to_identity = each.value.access_application.auto_redirect_to_identity
  allowed_idps              = each.value.access_application.allowed_idps
  app_launcher_visible      = each.value.access_application.app_launcher_visible

  policies = [
    for policy_key in keys(each.value.policies) : {
      id         = cloudflare_zero_trust_access_policy.this[jsonencode([each.key, policy_key])].id
      precedence = index(keys(each.value.policies), policy_key) + 1
    }
  ]

  oauth_configuration = each.value.oauth_configuration
}
