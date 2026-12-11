require 'rails_helper'

RSpec.describe AccountSubscription do
  describe '#add_quantity!' do
    it 'keeps the average price of the line when the new units cost less' do
      subscription = create(:account_subscription)
      subscription.items.create!(stripe_product_id: 'prod_prof', name: 'Profissionais', kind: 'addon', quantity: 8, unit_amount: 5900)

      item = subscription.add_quantity!(stripe_product_id: 'prod_prof', stripe_price_id: 'price_prof', name: 'Profissionais',
                                        quantity: 2, unit_amount: 2900)

      expect(item).to have_attributes(quantity: 10, unit_amount: 5300)
      expect(subscription.held_quantities).to eq('prod_prof' => 10)
    end
  end
end
