require 'rails_helper'

describe BrandName do
  describe '.current' do
    it 'uses the installation name set in Super Admin' do
      create(:installation_config, name: 'INSTALLATION_NAME', value: 'Clínica Brand')
      GlobalConfig.clear_cache

      expect(described_class.current).to eq('Clínica Brand')
    end

    it 'falls back to Auris when no installation name is set' do
      GlobalConfig.clear_cache

      expect(described_class.current).to eq('Auris')
    end
  end
end
