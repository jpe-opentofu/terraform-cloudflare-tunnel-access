module "tunnel_access" {
  source = "../../"

  account_id    = var.account_id
  zone_id       = var.zone_id
  tunnel_name   = var.tunnel_name
  tunnel_secret = var.tunnel_secret
  services = {
    application = {
      hostname       = "app.example.com"
      origin_service = "http://192.0.2.10:8080"
      origin_request = {
        connect_timeout    = 10
        http2_origin       = true
        http_host_header   = "origin.example.net"
        keep_alive_timeout = 30
      }
      policies = {
        operators = {
          name             = "Example operators"
          session_duration = "8h"
          include = {
            emails        = ["operator@example.com"]
            email_domains = ["example.net"]
            groups        = ["example-operators"]
          }
        }
      }
    }
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
