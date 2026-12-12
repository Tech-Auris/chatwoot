# The secret AurisChat signs the "Enviar evento de webhook" calls of automations and macros with
# (X-Chatwoot-Timestamp + X-Chatwoot-Signature, see Webhooks::Trigger), so the n8n flow on the other
# end can tell the call really came from here. One per installation: generated on first use, copied
# and rotated in Super Admin → Settings → Automations. Kept in an InstallationConfig, encrypted when
# Active Record encryption is configured.
class AutomationRules::WebhookSecret
  CONFIG_NAME = 'AUTOMATION_WEBHOOK_SECRET'.freeze

  class << self
    def value
      config = InstallationConfig.create_or_find_by!(name: CONFIG_NAME) { |new_config| new_config.value = encrypt(generate) }
      decrypt(config.value)
    end

    def regenerate!
      secret = generate
      config = InstallationConfig.find_or_initialize_by(name: CONFIG_NAME)
      config.update!(value: encrypt(secret))
      secret
    end

    private

    def generate
      SecureRandom.base58(32)
    end

    def encrypt(secret)
      Chatwoot.encryption_configured? ? encryptor.encrypt(secret) : secret
    end

    def decrypt(stored)
      encryptor.encrypted?(stored) ? encryptor.decrypt(stored) : stored
    end

    def encryptor
      ActiveRecord::Encryption.encryptor
    end
  end
end
