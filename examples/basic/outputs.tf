output "tunnel_id" {
  description = "Created Cloudflare Tunnel ID."
  value       = module.tunnel_access.tunnel_id
}

output "hostnames" {
  description = "Published hostnames, keyed by service key."
  value       = module.tunnel_access.hostnames
}
