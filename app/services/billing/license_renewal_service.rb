# What the team does to a license period (LicenseRenewal) on Super Admin →
# Financeiro → Renovações: bill it in Stripe, register a payment that came in
# by hand, release the boleto or the recurring card, negotiate the amount and
# cancel the renewal. Every change is recorded on the account's billing
# history.
class Billing::LicenseRenewalService
  class InvalidTransition < StandardError; end

  OPTIONS = { 'boleto' => :boleto_enabled_at, 'card_recurring' => :card_recurring_enabled_at }.freeze

  def initialize(renewal:, client: nil)
    @renewal = renewal
    @client = client
  end

  # Opens the period that comes after `from`, for the cycle the customer is on
  # — or `cycle`, the one a period paid on another cycle moved them to (a
  # commercial offer), which the new period keeps.
  # The amount is a first guess (the list price the subscription recorded); the
  # renewal page prices it again until the customer picks how to pay.
  def self.open_period(account:, from:, quote: nil, cycle: nil)
    subscription = account.account_subscription
    period = LicenseRenewal.new(
      account: account,
      sales_quote: quote || subscription&.sales_quote,
      billing_cycle: cycle,
      amount: subscription&.cycle_amount.to_i.nonzero? || quote&.effective_total_amount || 0,
      status: :pending
    )
    period.update!(due_on: from + LicenseRenewal.months_for(period.billing_cycle).months)
    period
  end

  def issue_invoice!
    raise InvalidTransition, 'Esta renovação já foi faturada' unless renewal.status_pending?
    raise InvalidTransition, 'Conta sem cliente do Stripe vinculado' if customer_id.blank?

    invoice = client.create_invoice(
      customer_id: customer_id,
      items: [{ description: description, unit_amount: pricing.charge_for(renewal.payment_method || 'pix'), quantity: 1 }],
      days_until_due: days_until_due,
      description: description,
      metadata: { license_renewal_id: renewal.id }
    )
    renewal.update!(status: :invoiced, stripe_invoice_id: invoice.id, hosted_invoice_url: invoice.try(:hosted_invoice_url))
    renewal
  end

  # The money came in outside the page (a transfer, a payment the webhook
  # missed).
  def register_payment!(paid_via:)
    raise InvalidTransition, 'Esta renovação não está em aberto' unless renewal.open?

    Billing::RegisterRenewalPaymentService.new(renewal: renewal, paid_via: paid_via, client: client).perform
  end

  def enable_option!(option)
    column = OPTIONS[option.to_s]
    raise InvalidTransition, 'Opção desconhecida' if column.nil?
    raise InvalidTransition, 'Esta renovação não está em aberto' unless renewal.open?

    renewal.update!(column => Time.current)
    record('renewal_option_enabled', option: option.to_s)
    renewal
  end

  # The amount the consultant negotiated replaces the list price of the cycle;
  # the PIX discount still applies on top. Blank goes back to the list price.
  # A payment the customer already opened is dropped, so they pick again at
  # the new amount.
  def adjust_amount!(amount:, reason:)
    raise InvalidTransition, 'Esta renovação não está em aberto' unless renewal.open?
    raise InvalidTransition, 'Informe o motivo do ajuste' if reason.blank?

    previous = renewal.amount_override
    drop_open_payment
    renewal.update!(amount_override: amount.presence&.to_i, override_reason: reason)
    record('renewal_amount_adjusted', from: previous, to: renewal.amount_override, reason: reason)
    renewal
  end

  # Clause 9.4: the customer gave up the renewal. The period is cancelled, the
  # one its payment opened goes with it, and the account is suspended at once.
  # A refund is made by hand by the finance team.
  def cancel!(reason:)
    raise InvalidTransition, 'Informe o motivo do cancelamento' if reason.blank?
    raise InvalidTransition, 'Esta renovação não pode mais ser cancelada' unless renewal.cancellable?

    renewal.with_lock do
      next_period&.update!(status: :cancelled, cancelled_at: Time.current, cancel_reason: reason) if renewal.status_paid?
      renewal.update!(status: :cancelled, cancelled_at: Time.current, cancel_reason: reason)
      renewal.account.update!(status: :suspended)
      record('renewal_cancelled', reason: reason, paid: renewal.paid_at.present?)
    end
    renewal
  end

  private

  attr_reader :renewal

  def client
    @client ||= Integrations::Stripe::Client.new
  end

  def pricing
    Billing::RenewalPricing.new(renewal)
  end

  def drop_open_payment
    return unless renewal.payment_chosen?

    Integrations::Asaas::Client.new.delete_installment(renewal.asaas_installment_id) if renewal.asaas_installment_id.present?
    renewal.update!(payment_method: nil, inter_txid: nil, inter_pix_payload: nil, asaas_installment_id: nil, asaas_invoice_url: nil,
                    stripe_checkout_session_id: nil)
  rescue Integrations::Asaas::Client::Error => e
    Rails.logger.info("[renewal] asaas installment #{renewal.asaas_installment_id} not removed: #{e.message}")
    renewal.update!(payment_method: nil, asaas_installment_id: nil, asaas_invoice_url: nil)
  end

  def next_period
    LicenseRenewal.open_periods.where(account: renewal.account).where('due_on > ?', renewal.due_on).order(:due_on).first
  end

  def customer_id
    renewal.account.stripe_customer_id
  end

  def description
    "#{BrandName.current} — renovação #{renewal.due_on.strftime('%m/%Y')}"
  end

  # The invoice falls due on the day the period does. A period already past due
  # is billed for tomorrow, since Stripe counts days from today.
  def days_until_due
    [(renewal.due_on - Date.current).to_i, 1].max
  end

  def record(event, **metadata)
    renewal.account.billing_events.create!(event: event, sales_quote: renewal.sales_quote,
                                           metadata: metadata.merge(license_renewal_id: renewal.id).compact)
  end
end
