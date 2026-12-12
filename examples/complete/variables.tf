variable "account_id" {
  description = "Cloudflare account ID."
  type        = string
}

variable "zone_id" {
  description = "Cloudflare zone ID."
  type        = string
}

variable "tunnel_name" {
  description = "Name for the Cloudflare Tunnel."
  type        = string
  default     = "example-tunnel"
}

variable "tunnel_secret" {
  description = "Optional base64-encoded Cloudflare Tunnel secret."
  type        = string
  default     = null
  sensitive   = true
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token with tunnel, Access and DNS edit permissions."
  type        = string
  sensitive   = true
}
