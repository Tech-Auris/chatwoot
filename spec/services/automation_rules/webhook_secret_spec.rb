require 'rails_helper'

describe AutomationRules::WebhookSecret do
  describe '.value' do
    it 'generates the secret once and keeps returning it' do
      secret = described_class.value

      expect(secret).to be_present
      expect(described_class.value).to eq(secret)
      expect(InstallationConfig.where(name: described_class::CONFIG_NAME).count).to eq(1)
    end

    it 'stores the secret encrypted when encryption is configured' do
      skip('encryption keys missing') unless Chatwoot.encryption_configured?

      secret = described_class.value

      expect(InstallationConfig.find_by(name: described_class::CONFIG_NAME).value).not_to eq(secret)
    end
  end

  describe '.regenerate!' do
    it 'replaces the secret with a new one' do
      old_secret = described_class.value

      new_secret = described_class.regenerate!

      expect(new_secret).not_to eq(old_secret)
      expect(described_class.value).to eq(new_secret)
    end
  end
end
