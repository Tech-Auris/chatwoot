# What an unpaid postpaid token invoice does, day by day (run every morning by
# Billing::TokenLadderJob), and how it ends:
#
# - due date (day 5): the saved card is charged, once;
# - day after (day 6): e-mail and WhatsApp, the AI is turned off in 5 days;
# - AI_OFF_AFTER_DAYS after the due date (day 11): the AI is turned off
#   (Billing::DelinquencyLadder `token_overdue`, never the account), with its
#   notice unless the AI was off already;
# - paid (`settle!`, Stripe or Asaas webhook): the AI comes back once no other
#   token invoice holds it, with a "payment received" notice after a warning.
#
# Before a warning or turning the AI off, the invoice is read again from
# Stripe: a payment whose webhook was lost must not turn off a paying
# customer's AI.
class Billing::TokenInvoiceLadder
  attr_reader :token_invoice

  delegate :account, to: :token_invoice

  def initialize(token_invoice)
    @token_invoice = token_invoice
  end

  def advance!(today = local_today)
    return unless token_invoice.status_open?

    charge_card! if charge_due?(today)
    overdue_steps!(today) if token_invoice.reload.status_open? && today >= token_invoice.overdue_on
  end

  # Paid, through any way (card, invoice link, boleto). Idempotent: Stripe
  # and Asaas resend.
  def settle!(paid_via: nil)
    paid = token_invoice.with_lock do
      next false unless token_invoice.status_open?

      token_invoice.update!(status: :paid, paid_at: Time.current)
    end
    return unless paid

    record('token_payment_received', paid_via: paid_via)
    release_ai!
    notify('token_paid') if token_invoice.overdue_notice_at.present?
  end

  # Cancelled by the finance team in Stripe: it no longer holds the AI.
  def void!
    voided = token_invoice.with_lock { token_invoice.status_open? && token_invoice.update!(status: :void) }
    return unless voided

    record('token_invoice_voided')
    release_ai!
  end

  private

  def overdue_steps!(today)
    return if synced_closed?

    warn_overdue! if token_invoice.overdue_notice_at.nil?
    turn_ai_off! if ai_off_due?(today)
  end

  # Once, on the due date, on the saved card.
  def charge_due?(today)
    today >= token_invoice.due_on && token_invoice.charge_attempted_at.nil? &&
      account.token_payment_method_card? && account.token_payment_method_id.present?
  end

  def ai_off_due?(today)
    today >= token_invoice.ai_off_on && token_invoice.ai_off_at.nil?
  end

  def charge_card!
    token_invoice.update!(charge_attempted_at: Time.current)
    invoice = client.charge_invoice(token_invoice.stripe_invoice_id, payment_method_id: account.token_payment_method_id)
    record('token_charge_attempted', paid: invoice.status == 'paid')
    settle!(paid_via: 'card') if invoice.status == 'paid'
  rescue Integrations::Stripe::Client::Error => e
    record('token_charge_failed', error: e.message.truncate(250))
  end

  # Paid or voided in Stripe without us hearing about it.
  def synced_closed?
    invoice = client.retrieve_invoice(token_invoice.stripe_invoice_id)
    return false if invoice.status == 'open'

    invoice.status == 'paid' ? settle!(paid_via: 'stripe') : void!
    true
  end

  def warn_overdue!
    token_invoice.update!(overdue_notice_at: Time.current)
    notify('token_overdue')
  end

  def turn_ai_off!
    token_invoice.update!(ai_off_at: Time.current)
    turned_off = Billing::DelinquencyLadder.new(account).hold!(:token_overdue)
    notify('token_ai_disabled') if turned_off
  end

  # Another unpaid invoice past its AI-off date keeps the AI off.
  def release_ai!
    return if account.token_invoices.status_open.where.not(ai_off_at: nil).exists?

    Billing::DelinquencyLadder.new(account).release!(:token_overdue)
  end

  def notify(kind)
    Billing::TokenNoticeJob.perform_later(account.id, kind, Billing::TokenNoticeService.invoice_cycle(token_invoice), token_invoice.id)
  end

  def record(event, **metadata)
    account.billing_events.create!(event: event, metadata: { invoice_id: token_invoice.stripe_invoice_id, **metadata }.compact)
  end

  def local_today
    Time.current.in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).to_date
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
