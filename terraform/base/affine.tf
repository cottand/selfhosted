resource "tls_private_key" "affine" {
  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "vault_kv_secret_v2" "affine_auth" {
  mount = "secret"
  name  = "/nomad/job/affine/auth"
  data_json = jsonencode({
    privateKey = tls_private_key.affine.private_key_pem
  })
  custom_metadata {
    data = {
      "tf_managed" = "true"
    }
  }
}
