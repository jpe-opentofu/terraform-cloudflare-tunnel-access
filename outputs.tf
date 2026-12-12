output "tunnel_id" {
  description = "ID of the Cloudflare Tunnel."
  value       = cloudflare_zero_trust_tunnel_cloudflared.this.id
}

output "tunnel_token" {
  description = "Sensitive connector token for the Cloudflare Tunnel."
  value       = data.cloudflare_zero_trust_tunnel_cloudflared_token.this.token
  sensitive   = true
}

output "hostnames" {
  description = "Service hostnames routed through the tunnel, keyed by service key."
  value = {
    for service_key, service in var.services : service_key => service.hostname
  }
}

output "dns_record_target" {
  description = "CNAME target for DNS records pointing to this Tunnel."
  value       = "${cloudflare_zero_trust_tunnel_cloudflared.this.id}.cfargotunnel.com"
}

output "access_application_ids" {
  description = "Cloudflare Access application IDs, keyed by service key."
  value = {
    for service_key, application in cloudflare_zero_trust_access_application.this : service_key => application.id
  }
}
