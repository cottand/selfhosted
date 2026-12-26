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
      id         = "aa45a6d2-a81b-4e2d-9069-cf0e1058047b"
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

resource "cloudflare_zero_trust_access_application" "mealie" {
  domain     = "mealie.dcotta.com"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  auto_redirect_to_identity = true

  name = "mealie.dcotta.com"

  allowed_idps = [cloudflare_zero_trust_access_identity_provider.passkey.id]

  destinations = [
    {
      uri = "mealie.dcotta.com"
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

// Lets anyone through Access, for files that hold nothing private.
resource "cloudflare_zero_trust_access_policy" "public_bypass" {
  account_id = local.cloudflare.account_id
  name       = "Public files (bypass)"
  decision   = "bypass"

  include = [
    {
      everyone = {}
    },
  ]
}

locals {
  ave_pwa_files = [
    "manifest.webmanifest",
    "icon.svg",
    "icon-192.png",
    "icon-512.png",
    "icon-maskable-512.png",
    "apple-touch-icon.png",
  ]
}

// The PWA's manifest and icons are public, so ave installs as an app behind
// Access: browsers and Android's app installer fetch them without the Access
// cookie. Access applies the most specific path, so the rest of
// ave.dcotta.com stays behind the ave application above.
resource "cloudflare_zero_trust_access_application" "ave_pwa" {
  domain     = "ave.dcotta.com/manifest.webmanifest"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  name                 = "ave.dcotta.com PWA files"
  app_launcher_visible = false

  destinations = [
    for path in local.ave_pwa_files : {
      type = "public"
      uri  = "ave.dcotta.com/${path}"
    }
  ]

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.public_bypass.id
      precedence = 1
    },
  ]
}

locals {
  # mealie's backend serves the manifest, and every image it references is under
  # icons/ or screenshots/
  mealie_pwa_paths = [
    "manifest.webmanifest",
    "icons/*",
    "screenshots/*",
  ]
}

// Same as ave_pwa, so mealie installs as an app (and can be shared to on Android)
resource "cloudflare_zero_trust_access_application" "mealie_pwa" {
  domain     = "mealie.dcotta.com/manifest.webmanifest"
  type       = "self_hosted"
  account_id = local.cloudflare.account_id

  name                 = "mealie.dcotta.com PWA files"
  app_launcher_visible = false

  destinations = [
    for path in local.mealie_pwa_paths : {
      type = "public"
      uri  = "mealie.dcotta.com/${path}"
    }
  ]

  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.public_bypass.id
      precedence = 1
    },
  ]
}
