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
        for service in values(var.services) : {
          hostname       = service.hostname
          service        = service.origin_service
          origin_request = service.origin_request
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
  for_each = var.services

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
  domain     = each.value.hostname
  name       = "${var.tunnel_name}-${each.key}"
  type       = "self_hosted"

  policies = [
    for policy_key in keys(each.value.policies) : {
      id         = cloudflare_zero_trust_access_policy.this[jsonencode([each.key, policy_key])].id
      precedence = index(keys(each.value.policies), policy_key) + 1
    }
  ]
}
