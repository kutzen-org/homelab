terraform {
  encryption {
    key_provider "pbkdf2" "state_key" {
      passphrase = var.state_encryption_passphrase
    }

    method "aes_gcm" "encrypted" {
      keys = key_provider.pbkdf2.state_key
    }

    state {
      method   = method.aes_gcm.encrypted
      enforced = true
    }

    plan {
      method   = method.aes_gcm.encrypted
      enforced = true
    }
  }
}
