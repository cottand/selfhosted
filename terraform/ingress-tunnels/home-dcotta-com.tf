resource "cloudflare_zero_trust_access_application" "home" {
  domain     = "home.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "home.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]


  destinations = [
    {
      uri = "home.dcotta.com"
    },
  ]

  // click-ops'd for email privacy
  policies = [
    {
      id       = "12bdf1df-2e81-4208-a74d-2fa2c2420f19"
      precedence = 1
      # (1 unchanged attribute hidden)
    },
  ]
}

resource "cloudflare_zero_trust_access_identity_provider" "passkey" {
  name = "DCotta.com Passkeys"
  type = "passkeys"

  account_id = local.cloudflare.account_id

  config = {
    login_page_auto_prompt = true
  }
}

