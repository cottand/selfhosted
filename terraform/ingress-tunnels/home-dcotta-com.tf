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
      id       = "aa45a6d2-a81b-4e2d-9069-cf0e1058047b"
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


resource "cloudflare_zero_trust_access_application" "notes" {
  domain     = "notes.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "notes.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]

  destinations = [
    {
      uri = "notes.dcotta.com"
    },
  ]

  // same click-ops'd policy as home.dcotta.com
  policies = [
    {
      id         = "12bdf1df-2e81-4208-a74d-2fa2c2420f19"
      precedence = 1
    },
  ]
}

resource "cloudflare_zero_trust_access_application" "hermes" {
  domain     = "hermes.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "hermes.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]

  destinations = [
    {
      uri = "hermes.dcotta.com"
    },
  ]

  policies = [
    {
      // Wide emails
      id         = "12bdf1df-2e81-4208-a74d-2fa2c2420f19"
      precedence = 1
    },
  ]
}

resource "cloudflare_zero_trust_access_application" "ave" {
  domain     = "ave.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "ave.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]

  destinations = [
    {
      uri = "ave.dcotta.com"
    },
  ]

  policies = [
    {
      // Wide emails
      id         = "12bdf1df-2e81-4208-a74d-2fa2c2420f19"
      precedence = 1
    },
  ]
}
