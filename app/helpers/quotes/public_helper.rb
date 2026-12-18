# Amounts, dates and labels of the patient's proposal page, written out in Brazilian Portuguese
# (the app registers the locale as pt_BR, while rails-i18n ships its formats under pt-BR).
module Quotes::PublicHelper
  STATUS_LABELS = {
    'sent' => 'Aguardando sua resposta', 'viewed' => 'Aguardando sua resposta', 'approved' => 'Aprovada',
    'rejected' => 'Recusada', 'awaiting_financing' => 'Aguardando financiamento', 'executed' => 'Executada', 'expired' => 'Expirada'
  }.freeze
  METHOD_LABELS = { 'pix' => 'no Pix', 'card' => 'no cartão', 'boleto' => 'no boleto', 'cash' => 'em dinheiro' }.freeze

  def quote_amount(cents)
    number_to_currency((cents || 0) / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
  end

  def quote_date(date)
    date&.strftime('%d/%m/%Y')
  end

  def quote_status_label(quote)
    STATUS_LABELS[quote.status]
  end

  def quote_condition(quote)
    installments = quote.calculation.installments
    condition = installments.size == 1 ? 'À vista' : "#{installments.size}x de #{quote_amount(installments.last)}"
    condition += " (primeira de #{quote_amount(installments.first)})" if installments.size > 1 && installments.first != installments.last
    method = METHOD_LABELS[quote.suggested_method]
    method ? "#{condition}, #{method}" : condition
  end

  # "Falar com a clínica": back to the WhatsApp number of the conversation the proposal went out in.
  def quote_whatsapp_url(quote)
    number = quote.conversation&.inbox&.channel.try(:phone_number).to_s.gsub(/\D/, '')
    "https://wa.me/#{number}" if number.present?
  end
end
