require 'rails_helper'

RSpec.describe Billing::RenewalContractRequirement do
  let(:account) { create(:account) }
  let(:quote) { create(:sales_quote, status: :converted, billing_cycle: :annual, account: account) }
  let(:renewal) { create(:license_renewal, account: account, sales_quote: quote) }
  let!(:v1) { SalesContractTemplate.current }

  def sign_contract(template)
    SalesContract.create!(sales_quote: quote, sales_contract_template: template, status: :signed, signed_at: 1.year.ago,
                          person_type: 'pf', payment_method: 'pix', data: { 'email' => 'a@b.com' })
  end

  it 'asks a customer who never signed through the hiring area to sign' do
    expect(described_class.new(renewal).signature_required?).to be(true)
  end

  it 'lets a customer who signed the version in force just accept' do
    sign_contract(v1)

    expect(described_class.new(renewal).signature_required?).to be(false)
  end

  it 'asks again when a later version was published as requiring a new signature' do
    sign_contract(v1)
    SalesContractTemplate.publish!(content: '<p>v2</p>', created_by_name: 'Jurídico', requires_resign_on_renewal: true)

    expect(described_class.new(renewal).signature_required?).to be(true)
  end

  it 'does not ask again for a later version that was not marked' do
    sign_contract(v1)
    SalesContractTemplate.publish!(content: '<p>v2</p>', created_by_name: 'Jurídico')

    expect(described_class.new(renewal).signature_required?).to be(false)
  end

  describe '#satisfied?' do
    it 'needs the terms accepted' do
      sign_contract(v1)
      expect(described_class.new(renewal).satisfied?).to be(false)

      renewal.update!(terms_accepted_at: Time.current)
      expect(described_class.new(renewal).satisfied?).to be(true)
    end

    it 'needs the renewal contract signed when a signature is required' do
      renewal.update!(terms_accepted_at: Time.current)
      expect(described_class.new(renewal).satisfied?).to be(false)

      contract = SalesContract.create!(account: account, license_renewal: renewal, sales_contract_template: v1, status: :signed,
                                       signed_at: Time.current, person_type: 'pf', payment_method: 'pix', data: { 'email' => 'a@b.com' })
      renewal.update!(sales_contract: contract)
      expect(described_class.new(renewal.reload).satisfied?).to be(true)
    end
  end
end
