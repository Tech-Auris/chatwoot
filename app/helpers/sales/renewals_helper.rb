# The payment choices of the renewal page (Sales::RenewalsController): PIX à
# vista with the cycle's discount and the card without interest always; the
# boleto and the recurring card once the consultant released them.
module Sales::RenewalsHelper
  def renewal_payment_options(renewal, pricing)
    count = pricing.installments
    parcels = "#{count}x de #{proposal_amount(pricing.installment_amount)} sem juros"
    options = [
      { value: 'pix', title: 'PIX à vista',
        detail: "#{pricing.pix_discount_percent}% de desconto · #{proposal_amount(pricing.pix_amount)}" },
      { value: 'card', title: "Cartão de crédito em #{count}x", detail: parcels }
    ]
    options << { value: 'boleto', title: "Boleto em #{count}x", detail: parcels } if renewal.boleto_available?
    if renewal.card_recurring_available?
      options << { value: 'card_recurring', title: 'Cartão de crédito recorrente',
                   detail: "#{count} cobranças mensais de #{proposal_amount(pricing.installment_amount)}" }
    end
    options
  end

  def renewal_date(date)
    date.strftime('%d/%m/%Y')
  end
end
