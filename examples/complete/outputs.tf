output "tunnel_id" {
  description = "Created Cloudflare Tunnel ID."
  value       = module.tunnel_access.tunnel_id
}

output "tunnel_token" {
  description = "Sensitive Cloudflare Tunnel connector token."
  value       = module.tunnel_access.tunnel_token
  sensitive   = true
}

output "hostnames" {
  description = "Published hostnames, keyed by service key."
  value       = module.tunnel_access.hostnames
}

output "access_application_ids" {
  description = "Access application IDs, keyed by service key."
  value       = module.tunnel_access.access_application_ids
}
