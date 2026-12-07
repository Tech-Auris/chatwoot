FactoryBot.define do
  factory :account_subscription do
    account
    billing_cycle { 'annual' }
    payment_method { 'pix' }
    cycle_started_on { Date.current }
  end

  factory :upgrade_order do
    account
    kind { 'recurring' }
    items do
      [{ 'stripe_product_id' => 'prod_prof', 'stripe_price_id' => 'price_prof_year', 'name' => 'Profissional adicional',
         'quantity' => 1, 'unit_amount' => 108_000 }]
    end
    months_remaining { 11 }
    amount { 99_000 }
    charge_amount { 89_925 }
    payment_method { 'pix' }
    status { 'pending' }
  end
end
