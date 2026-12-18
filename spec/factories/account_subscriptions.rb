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

FactoryBot.define do
  # One channel add-on with 20% off, three months before a semiannual renewal.
  factory :commercial_offer do
    account
    status { 'sent' }
    expires_at { 7.days.from_now }
    items do
      [{ 'kind' => 'recurring', 'stripe_product_id' => 'prod_channel', 'stripe_price_id' => 'price_channel_6m', 'name' => 'Canal extra',
         'quantity' => 1, 'unit_amount' => 60_000, 'list_amount' => 30_000, 'amount' => 24_000,
         'adjustment' => { 'kind' => 'percent', 'value' => 20.0, 'reason' => 'Fechamento até sexta', 'by' => 'Gustavo' } }]
    end
    blocks { { 'recurring' => { 'amount' => 24_000, 'pix_amount' => 23_400, 'max_installments' => 3, 'months_remaining' => 3 } } }
    amount { 24_000 }
    pix_amount { 23_400 }
    max_installments { 3 }
  end
end
