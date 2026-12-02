resource "cloudflare_zero_trust_access_application" "mmd-racing" {
  domain     = "upload-slotcars.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "upload-slotcars.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]


  destinations = [
    {
      uri = "upload-slotcars.dcotta.com"
    },
  ]

  // click-ops'd for email privacy
  policies = [
    {
      // MMD racing emails
      id       = "a50abd11-ced4-4c57-9c2f-6e6d177f9091"
      precedence = 1
    },
  ]
}
