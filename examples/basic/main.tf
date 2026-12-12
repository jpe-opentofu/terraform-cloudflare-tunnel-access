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
      policies = {
        operators = {
          name = "Example application operators"
          include = {
            groups = ["example-operators"]
          }
        }
      }
    }
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}
