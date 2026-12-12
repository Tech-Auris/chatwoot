# How an account pays its postpaid token invoices (`accounts.token_payment_method`):
#
# - card: saved through a Stripe setup session (the Tokens step of the
#   proposal, or Minha assinatura → "Cadastrar cartão"). It becomes the default
#   card of the Stripe customer and is charged on the due date
#   (Billing::TokenInvoiceLadder);
# - boleto: allowed by the finance team (Super Admin → Financeiro → Vínculos),
#   which is what the seller's "dispensar cartão" on the proposal means too.
#
# Either one keeps the AI on (Billing::TokenPaymentRequirement), so saving one
# releases the `token_payment_missing` hold. Every change is in the account's
# billing history.
class Billing::TokenPaymentMethod
  pattr_initialize :account

  # `setup_intent_id` is what the setup session returns (`seti_…`); a card id
  # (`pm_…`) is taken as it is.
  def save_card!(setup_intent_id)
    payment_method_id, customer_id = resolve_card(setup_intent_id)
    client.set_default_payment_method(customer_id, payment_method_id) if customer_id.present?
    account.update!(token_payment_method: :card, token_payment_method_id: payment_method_id, token_payment_missing_since: nil)
    record('token_card_saved', payment_method_id: payment_method_id)
    release!
  end

  def allow_boleto!(allowed)
    if allowed
      account.update!(token_payment_method: :boleto, token_payment_missing_since: nil)
      record('token_boleto_enabled')
      release!
    else
      account.update!(token_payment_method: account.token_payment_method_id.present? ? :card : :none)
      record('token_boleto_disabled')
    end
  end

  # What the proposal settled at the Tokens step: the card saved there, or the
  # card waived by the seller (boleto). Run when the sale becomes an account,
  # when the card arrives after that, and to backfill the older accounts
  # (rake billing:backfill_token_payment_methods). Returns the method adopted.
  def adopt_from_quote!(quote)
    return unless account.token_payment_method_none?

    if quote&.token_payment_method_id.present?
      save_card!(quote.token_payment_method_id)
      'card'
    elsif quote&.token_card_waived_at.present?
      allow_boleto!(true)
      'boleto'
    end
  end

  # "Visa final 4242", for Minha assinatura. Nil when Stripe does not answer.
  def card_label
    return if account.token_payment_method_id.blank?

    card = client.retrieve_payment_method(account.token_payment_method_id)['card']
    card && I18n.t('billing_token_notice.card_label', brand: card['brand'].to_s.capitalize, last4: card['last4'])
  rescue Integrations::Stripe::Client::Error
    nil
  end

  private

  def resolve_card(id)
    return [id, account.stripe_customer_id] if id.start_with?('pm_')

    intent = client.retrieve_setup_intent(id)
    [intent['payment_method'], intent['customer'].presence || account.stripe_customer_id]
  end

  def release!
    Billing::DelinquencyLadder.new(account).release!(:token_payment_missing)
  end

  def record(event, **metadata)
    account.billing_events.create!(event: event, metadata: metadata)
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
