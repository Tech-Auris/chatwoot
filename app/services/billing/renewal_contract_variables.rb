# The values of the contract template's `{{campos}}` for a renewal
# (Billing::RenewalContractService): the same fields as the sale
# (Sales::ContractVariables), filled from what the customer holds at the
# renewal price, the period that starts on the due date and the method picked.
module Billing::RenewalContractVariables
  module_function

  def for(renewal:, pricing:, data:, payment_method:)
    data = data.stringify_keys
    Sales::ContractVariables.contractor(data).merge(
      endereco: data['endereco'],
      periodo_licenca: license_period(renewal),
      produtos: products(pricing),
      valor_total: money(pricing.total),
      valor_total_extenso: Sales::MoneyInWords.call(pricing.total),
      forma_pagamento: payment_terms(pricing, payment_method),
      descontos: renewal.amount_override.present? ? 'Valor negociado com o consultor' : 'Não há',
      data_contratacao: Date.current.strftime('%d/%m/%Y')
    )
  end

  def license_period(renewal)
    months = LicenseRenewal.months_for(renewal.billing_cycle)
    ends_on = renewal.due_on + months.months - 1.day
    "#{months} (#{Sales::MoneyInWords.number(months)}) meses, de #{renewal.due_on.strftime('%d/%m/%Y')} a #{ends_on.strftime('%d/%m/%Y')}"
  end

  def products(pricing)
    lines = pricing.lines.map do |line|
      name = ERB::Util.html_escape(line.name)
      line.quantity.to_i > 1 ? "<li>#{name} × #{line.quantity}</li>" : "<li>#{name}</li>"
    end
    "<ul>#{lines.join}</ul>"
  end

  def payment_terms(pricing, payment_method)
    if payment_method.to_s == 'pix'
      text = "à vista, via PIX, no valor de R$ #{money(pricing.pix_amount)} (#{Sales::MoneyInWords.call(pricing.pix_amount)})"
      return pricing.pix_discount_percent.positive? ? "#{text}, já com #{pricing.pix_discount_percent}% de desconto" : text
    end

    count = pricing.installments
    parcel = pricing.installment_amount
    means = { 'boleto' => 'por boleto bancário', 'card_recurring' => 'mensais e recorrentes no cartão de crédito' }
            .fetch(payment_method.to_s, 'no cartão de crédito')
    "#{count} (#{Sales::MoneyInWords.number(count)}) parcelas de R$ #{money(parcel)} (#{Sales::MoneyInWords.call(parcel)}) #{means}"
  end

  def money(cents)
    Sales::ReservationMessageBuilder.format_money(cents)
  end
end
