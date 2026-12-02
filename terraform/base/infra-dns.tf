locals {
  oci-control-machines = toset(jsondecode(file("../metal/oci_control.json")))
}

data "tailscale_device" "oci-control" {
  for_each = local.oci-control-machines
  hostname = each.value
}





# resource "cloudflare_record" "tailscale_as" {
#   // ts services
#   for_each = { "consul" = "100.65.55.172", "nomad" = "100.104.122.211", "vault" = "100.115.117.202" }
#   zone_id  = local.zoneIds["com"]
#   name     = each.key
#   type     = "A"
#   value    = "${each.value}"
#   ttl      = 60
#   comment  = "tf managed"
#   proxied  = false
# }
#

resource "cloudflare_dns_record" "vault" {
  for_each = local.oci-control-machines
  zone_id  = local.zoneIds["com"]
  name     = "vault"
  type     = "A"
  content  = data.tailscale_device.oci-control[each.value].addresses[0]
  ttl      = 60
  comment  = "tf managed"
  proxied  = false
}

moved {
  from = cloudflare_record.vault
  to   = cloudflare_dns_record.vault
}

module "tailscale_service_consul" {
  source = "../modules/cloudlfare-dns-to-tailscaile-service"

  cloudflare_zone_id = local.zoneIds["com"]

  tailscale_service_name = "svc:consul"
  cloudflare_dns_name = "consul"
}

module "tailscale_service_nomad" {
  source = "../modules/cloudlfare-dns-to-tailscaile-service"

  cloudflare_zone_id = local.zoneIds["com"]

  tailscale_service_name = "svc:nomad"
  cloudflare_dns_name = "nomad"
}

module "tailscale_service_traefik" {
  source = "../modules/cloudlfare-dns-to-tailscaile-service"

  cloudflare_zone_id = local.zoneIds["com"]

  tailscale_service_name = "svc:traefik"
  cloudflare_dns_name = "*.i"
}

