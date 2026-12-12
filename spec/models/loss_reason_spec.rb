require 'rails_helper'

RSpec.describe LossReason do
  describe 'ai_fallback' do
    it 'allows a single fallback reason' do
      create(:loss_reason, ai_fallback: true)
      other = build(:loss_reason, ai_fallback: true)

      expect(other).not_to be_valid
      expect(other.errors[:ai_fallback]).to be_present
    end

    it 'allows any number of reasons that are not the fallback' do
      create(:loss_reason, ai_fallback: true)
      create(:loss_reason)

      expect(build(:loss_reason)).to be_valid
    end
  end
end
