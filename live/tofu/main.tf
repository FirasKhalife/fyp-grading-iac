data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

locals {
  zone_id = data.cloudflare_zone.this.zone_id
  tunnel  = var.hosting == "tunnel" ? 1 : 0
}

# A remotely managed tunnel: its ingress lives in Cloudflare (below), so cloudflared on the host needs only the
# token, and the host opens no inbound port. Cloudflare generates the tunnel secret. Only with hosting = "tunnel".
resource "cloudflare_zero_trust_tunnel_cloudflared" "assay" {
  count = local.tunnel

  account_id = var.cloudflare_account_id
  name       = var.tunnel_name
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "assay" {
  count = local.tunnel

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.assay[0].id

  config = {
    ingress = [
      {
        hostname = var.hostname
        service  = var.origin_service
      },
      # Anything else that reaches the tunnel (another hostname pointed at it) gets a plain 404.
      {
        service = "http_status:404"
      },
    ]
  }
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "assay" {
  count = local.tunnel

  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.assay[0].id
}

# With hosting = "vercel": DNS only (grey cloud), as Vercel asks, so Vercel serves TLS and the cache itself.
# With hosting = "tunnel": proxied through Cloudflare to the tunnel.
resource "cloudflare_dns_record" "assay" {
  zone_id = local.zone_id
  name    = var.hostname
  type    = "CNAME"
  content = local.tunnel == 1 ? "${cloudflare_zero_trust_tunnel_cloudflared.assay[0].id}.cfargotunnel.com" : var.vercel_cname
  proxied = local.tunnel == 1
  ttl     = 1 # automatic
  comment = local.tunnel == 1 ? "Assay demo through its Cloudflare Tunnel (fyp-grading-iac/live/tofu)" : "Assay offline demo on Vercel (fyp-grading-iac/live/tofu)"
}

# The tunnel resources were single before hosting became a choice; keep their state addresses.
moved {
  from = cloudflare_zero_trust_tunnel_cloudflared.assay
  to   = cloudflare_zero_trust_tunnel_cloudflared.assay[0]
}

moved {
  from = cloudflare_zero_trust_tunnel_cloudflared_config.assay
  to   = cloudflare_zero_trust_tunnel_cloudflared_config.assay[0]
}
