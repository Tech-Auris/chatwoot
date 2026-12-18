require 'rails_helper'

RSpec.describe Sales::RenewalsHelper do
  describe '#renewal_payment_options' do
    let(:quote) { create(:sales_quote, billing_cycle: cycle) }
    let(:renewal) { create(:license_renewal, sales_quote: quote, amount: 900_000) }
    let(:options) { helper.renewal_payment_options(renewal, Billing::RenewalPricing.new(renewal)).index_by { |option| option[:value] } }

    context 'with an annual renewal' do
      let(:cycle) { :annual }

      it 'previews the PIX with 10% off and the card in 12 parcels of the same pricing' do
        expect(options['pix']).to include(label: 'PIX à vista', amount: 810_000, full_amount: 900_000, discount_percent: 10)
        expect(options['card']).to include(label: 'Cartão de crédito sem juros', amount: 75_000, installments: 12, full_amount: 900_000)
        expect(options.keys).to eq(%w[pix card])
      end

      it 'adds the boleto and the recurring card once the consultant released them' do
        renewal.update!(boleto_enabled_at: Time.current, card_recurring_enabled_at: Time.current)

        expect(options['boleto']).to include(label: 'Boleto parcelado', amount: 75_000, installments: 12, full_amount: 900_000)
        expect(options['card_recurring']).to include(amount: 75_000, installments: 12, full_amount: 900_000)
      end

      it 'uses the amount the consultant negotiated' do
        renewal.update!(amount_override: 600_000)

        expect(options['pix']).to include(amount: 540_000, full_amount: 600_000)
        expect(options['card']).to include(amount: 50_000, full_amount: 600_000)
      end
    end

    context 'with a semiannual renewal' do
      let(:cycle) { :semiannual }

      it 'previews the PIX with 5% off and the card in 6 parcels' do
        expect(options['pix']).to include(amount: 855_000, full_amount: 900_000, discount_percent: 5)
        expect(options['card']).to include(amount: 150_000, installments: 6, full_amount: 900_000)
      end
    end
  end
end
