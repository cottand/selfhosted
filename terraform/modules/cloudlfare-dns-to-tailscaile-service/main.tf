/*
Maps a Cloudflare DNS address to a tailscale service cleanly, by addressing
the tailscale service by its IP rather than CNAME'ing its name directly

See https://www.akpain.net/blog/fixing-tailscale-dns/
 */
terraform {
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.22.0"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = "0.30.0"
    }
  }
}

locals {
  ipv4_regex_pattern = <<EOT

EOT
}

variable "tailscale_service_name" {
  type = string
}

variable "cloudflare_zone_id" {
  type = string
}

variable "cloudflare_dns_name" {
  type = string
}


data "tailscale_service" "tailscale_service" {
  name = var.tailscale_service_name
}


resource "cloudflare_dns_record" "tailscale_cnames" {
  for_each = toset([for addr in data.tailscale_service.tailscale_service.addrs : addr if can(regex("^((25[0-5]|(2[0-4]|1\\d|[1-9]|)\\d)\\.?\\b){4}$", addr))])
  zone_id  = var.cloudflare_zone_id
  name     = var.cloudflare_dns_name
  type     = "A"
  content  = each.value
  ttl      = 60
  comment  = "tf managed"
  proxied  = false
}


