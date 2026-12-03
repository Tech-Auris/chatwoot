require 'rails_helper'

RSpec.describe SalesDiscount do
  it 'requires a name and a percent between 0 and 100' do
    expect(build(:sales_discount, name: '')).not_to be_valid
    expect(build(:sales_discount, percent: 0)).not_to be_valid
    expect(build(:sales_discount, percent: 101)).not_to be_valid
    expect(build(:sales_discount, percent: 100)).to be_valid
  end

  it 'requires a positive amount in cents on a fixed discount, and no percent' do
    expect(build(:sales_discount, kind: 'fixed', percent: nil, amount_cents: nil)).not_to be_valid
    expect(build(:sales_discount, kind: 'fixed', percent: nil, amount_cents: 0)).not_to be_valid
    expect(build(:sales_discount, kind: 'fixed', percent: nil, amount_cents: 50_000)).to be_valid
    expect(build(:sales_discount, kind: 'other')).not_to be_valid
  end

  it 'drops blank and repeated product ids' do
    discount = create(:sales_discount, stripe_product_ids: ['prod_a', ' ', 'prod_a'])

    expect(discount.stripe_product_ids).to eq(['prod_a'])
  end

  describe '#label' do
    it 'leads with the percent on a partial discount' do
      expect(build(:sales_discount, name: 'Reunião', percent: 10).label).to eq('10% reunião')
    end

    it 'names a full waiver on its own' do
      expect(build(:sales_discount, name: 'Isenção config. integração API', percent: 100).label)
        .to eq('isenção config. integração API')
    end

    it 'keeps the decimals of a broken percentage' do
      expect(build(:sales_discount, name: 'Parceiro', percent: 7.5).label).to eq('7.5% parceiro')
    end

    it 'leads with the amount on a fixed discount' do
      expect(build(:sales_discount, name: 'Indicação parceiro', kind: 'fixed', amount_cents: 50_000).label).to eq('R$ 500 indicação parceiro')
      expect(build(:sales_discount, name: 'Parceiro', kind: 'fixed', amount_cents: 149_990).label).to eq('R$ 1.499,90 parceiro')
    end

    it 'keeps the casing of a code or acronym' do
      expect(build(:sales_discount, name: 'ANUAL597', percent: 33.44).label).to eq('33.44% ANUAL597')
      expect(build(:sales_discount, name: 'API', percent: 100).label).to eq('API')
      expect(build(:sales_discount, name: '100CONFIGAPI', percent: 100).label).to eq('100CONFIGAPI')
    end
  end

  it 'carries the kind and the amount in the snapshot a proposal keeps' do
    snapshot = build(:sales_discount, kind: 'fixed', percent: nil, amount_cents: 50_000).snapshot

    expect(snapshot).to include(kind: 'fixed', amount_cents: 50_000)
  end
end
