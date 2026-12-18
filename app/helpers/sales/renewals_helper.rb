# The payment choices of the renewal page (Sales::RenewalsController): PIX à
# vista with the cycle's discount and the card without interest always; the
# boleto and the recurring card once the consultant released them.
#
# `title` and `detail` are what the payment step and the contract form show;
# `label`, `amount`, `installments` and `full_amount` feed the "Como você pode
# pagar" preview of the summary, from the same pricing the checkout charges.
module Sales::RenewalsHelper
  def renewal_payment_options(renewal, pricing)
    count = pricing.installments
    parcels = "#{count}x de #{proposal_amount(pricing.installment_amount)} sem juros"
    split = { amount: pricing.installment_amount, installments: count, full_amount: pricing.total }
    options = [
      { value: 'pix', title: 'PIX à vista', label: 'PIX à vista',
        detail: "#{pricing.pix_discount_percent}% de desconto · #{proposal_amount(pricing.pix_amount)}",
        amount: pricing.pix_amount, full_amount: pricing.total, discount_percent: pricing.pix_discount_percent },
      { value: 'card', title: "Cartão de crédito em #{count}x", label: 'Cartão de crédito sem juros', detail: parcels, **split }
    ]
    options << { value: 'boleto', title: "Boleto em #{count}x", label: 'Boleto parcelado', detail: parcels, **split } if renewal.boleto_available?
    if renewal.card_recurring_available?
      options << { value: 'card_recurring', title: 'Cartão de crédito recorrente', label: 'Cartão de crédito recorrente',
                   detail: "#{count} cobranças mensais de #{proposal_amount(pricing.installment_amount)}", **split }
    end
    options
  end

  def renewal_date(date)
    date.strftime('%d/%m/%Y')
  end
end
