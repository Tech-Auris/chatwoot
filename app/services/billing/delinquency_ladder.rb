# The delinquency ladder: what an unpaid Stripe subscription charge does to the
# account, step by step, and how the account comes back when it is paid.
#
# - Day 0, the charge failed (`start!`): the account is overdue and the AI is
#   turned off (`ai_disabled`, nothing said to the patient); the team keeps
#   working.
# - Day SUSPENSION_DAYS, still unpaid (`advance!`, daily job): the account is
#   suspended. Patient messages that arrive from then on are kept, silently.
# - SUSPENDED_MESSAGES_RETENTION_DAYS into the suspension (`advance!`): the
#   messages kept during the suspension are deleted.
# - Paid with no other overdue invoice left (`settle!`): the account gets back
#   the status it had before, at any step.
#
# Each step warns the customer by e-mail and WhatsApp
# (Billing::OverdueNoticeJob): the failure on day 0, a reminder 5 days before
# the suspension, the last day, the suspension and the payment. Reminders only
# go out while the ladder will suspend the account (not after a status change
# by hand).
#
# Besides the license, the postpaid tokens hold the AI off for their own
# reasons (TOKEN_REASONS: an unpaid token invoice, no payment method for the
# tokens), through `hold!` and `release!`. The reasons add up: the AI stays
# off while any of them (or the license) is left, and only the license
# suspends the account. The status the account had before the first reason
# comes back when the last one goes.
#
# The ladder only touches what it changed itself: it remembers the status it
# found (`status_before_billing`) and the one it set last
# (`billing_hold_status`). An account the team moves to another status by hand
# is left alone until the payment, and the move is recorded. Every status
# write of the ladder goes through here.
class Billing::DelinquencyLadder
  SUSPENSION_DAYS = 10
  SUSPENDED_MESSAGES_RETENTION_DAYS = 30
  # Days are counted on the calendar of the customers, so a charge that failed
  # in the afternoon is still suspended by the morning job of the tenth day.
  TIME_ZONE = 'America/Sao_Paulo'.freeze
  # The ladder turns the AI off only from these: an account found with the AI
  # already off (or suspended) keeps the status the team gave it.
  AI_ON_STATUSES = %w[active payment_pending].freeze
  TOKEN_REASONS = %w[token_overdue token_payment_missing].freeze

  attr_reader :account

  def initialize(account)
    @account = account
  end

  # Stripe resends events and retries the charge, each failure arriving as a
  # new event: only the first one starts the ladder.
  def start!(invoice:, sales_quote: nil)
    started = account.with_lock do
      next false if account.billing_overdue?

      enter!(invoice, sales_quote)
      true
    end
    notify('failed', account.billing_overdue_since) if started
  end

  def advance!
    notice = account.with_lock do
      next unless account.billing_overdue?

      detect_manual_override!
      kind = suspend! if suspension_due?
      purge_suspended_messages! if purge_due?
      kind || reminder_due
    end
    notify(notice, account.billing_overdue_since) if notice
  end

  # Paid. The account comes back only when no other overdue invoice is left
  # open in Stripe; otherwise it stays on the ladder.
  def settle!(invoice:, sales_quote: nil)
    return unless account.billing_overdue?
    return if overdue_invoice_left?(invoice)

    cycle = account.with_lock do
      next unless account.billing_overdue?

      overdue_since = account.billing_overdue_since
      detect_manual_override!
      restore = owns_status?
      account.update!(status: restore ? status_after_license : account.status, **cleared_state)
      record('account_reactivated', sales_quote, invoice_id: invoice['id'], status: account.status, status_restored: restore,
                                                 ai_hold_reasons: account.billing_ai_hold_reasons.presence)
      overdue_since
    end
    notify('paid', cycle) if cycle
  end

  # A token reason turns the AI off (from AI_ON_STATUSES only). True when this
  # call is what turned it off, so the "AI off" notice is not sent when the
  # license (or the team) had it off already.
  def hold!(reason)
    raise ArgumentError, "unknown reason #{reason}" unless TOKEN_REASONS.include?(reason.to_s)

    account.with_lock do
      next false if hold_reasons.include?(reason.to_s)

      turned_off = !account.billing_hold? && AI_ON_STATUSES.include?(account.status)
      start_token_hold!(turned_off) unless account.billing_hold?
      account.update!(billing_ai_hold_reasons: hold_reasons + [reason.to_s])
      record('ai_disabled_by_billing', nil, reason: reason.to_s) if turned_off
      turned_off
    end
  end

  # The token reason is gone. With nothing else left (no other reason, no
  # license overdue), the account gets back the status it had. True when the
  # AI was given back.
  def release!(reason)
    account.with_lock do
      next false unless hold_reasons.include?(reason.to_s)

      account.update!(billing_ai_hold_reasons: hold_reasons - [reason.to_s])
      next false if account.billing_hold?

      detect_manual_override!
      restore = owns_status?
      account.update!(status: restore ? account.status_before_billing : account.status, status_before_billing: nil, billing_hold_status: nil)
      record('ai_restored_by_billing', nil, reason: reason.to_s, status: account.status, status_restored: restore)
      restore
    end
  end

  # When the account is suspended for not paying (the date the platform warns
  # about).
  def suspension_on
    account.billing_overdue_since && (local_date(account.billing_overdue_since) + SUSPENSION_DAYS.days)
  end

  private

  def enter!(invoice, sales_quote)
    disable_ai = AI_ON_STATUSES.include?(account.status) && !Billing::PrepaidTokenBalance.available?(account)
    status = disable_ai ? 'ai_disabled' : account.status
    # A token hold already keeps the status from before it.
    before = account.billing_ai_hold_reasons.any? ? account.status_before_billing : account.status
    account.update!(billing_overdue_since: Time.current, billing_invoice_url: invoice['hosted_invoice_url'],
                    status_before_billing: before, status: status, billing_hold_status: status)
    record('payment_failed', sales_quote, invoice_id: invoice['id'], status: account.status_before_billing)
    record('ai_disabled_by_billing', sales_quote, invoice_id: invoice['id']) if disable_ai
  end

  def hold_reasons
    account.billing_ai_hold_reasons
  end

  def start_token_hold!(turned_off)
    status = turned_off ? 'ai_disabled' : account.status
    account.update!(status_before_billing: account.status, status: status, billing_hold_status: status)
  end

  # The license is paid; a token reason left keeps the AI off (and the account
  # out of the suspension).
  def status_after_license
    return account.status_before_billing if account.billing_ai_hold_reasons.empty?

    AI_ON_STATUSES.include?(account.status_before_billing) ? 'ai_disabled' : account.status_before_billing
  end

  # The ladder owns the status while the account is in the one it set last.
  def owns_status?
    account.billing_hold_status.present? && account.status == account.billing_hold_status
  end

  def detect_manual_override!
    return if account.billing_hold_status.blank? || owns_status?

    record('billing_manual_override', nil, from: account.billing_hold_status, to: account.status)
    account.update!(billing_hold_status: nil)
  end

  def suspension_due?
    owns_status? && !account.suspended? && suspension_on <= local_date(Time.current)
  end

  def suspend!
    account.update!(status: :suspended, billing_hold_status: :suspended, billing_suspended_at: Time.current)
    record('account_suspended', nil, overdue_since: account.billing_overdue_since)
    'suspended'
  end

  # Day 5 (5 days left) and day 9 (1 day left). Sent once per cycle by the
  # notice service, so a day the job did not run is caught up the next one.
  def reminder_due
    return unless owns_status? && !account.suspended?

    days_left = (suspension_on - local_date(Time.current)).to_i
    if days_left <= 1 then 'last_day'
    elsif days_left <= 5 then 'reminder'
    end
  end

  def notify(kind, cycle)
    Billing::OverdueNoticeJob.perform_later(account.id, kind, cycle.iso8601)
  end

  def purge_due?
    account.holding_messages? &&
      local_date(account.billing_suspended_at) + SUSPENDED_MESSAGES_RETENTION_DAYS.days <= local_date(Time.current)
  end

  # Once purged, the account stops keeping messages: from then on it drops
  # them like any suspended account.
  def purge_suspended_messages!
    counts = Billing::SuspendedMessagesPurgeService.new(account: account, since: account.billing_suspended_at).perform
    account.update!(billing_suspended_at: nil)
    record('suspended_messages_purged', nil, **counts)
  end

  def overdue_invoice_left?(paid_invoice)
    return false if paid_invoice['customer'].blank?

    open_invoices = Integrations::Stripe::Client.new.list_invoices(status: 'open', customer_id: paid_invoice['customer'], limit: 100)
    open_invoices.data.any? { |invoice| invoice['id'] != paid_invoice['id'] && overdue?(invoice) }
  end

  # A card invoice has no due date: it is overdue once a charge was tried.
  def overdue?(invoice)
    invoice['due_date'].present? ? Time.zone.at(invoice['due_date']).past? : invoice['attempted'] == true
  end

  def local_date(time)
    time.in_time_zone(TIME_ZONE).to_date
  end

  # A token reason left keeps the status from before and the hold.
  def cleared_state
    license = { billing_overdue_since: nil, billing_invoice_url: nil, billing_suspended_at: nil }
    return license.merge(status_before_billing: nil, billing_hold_status: nil) if account.billing_ai_hold_reasons.empty?

    license.merge(billing_hold_status: owns_status? ? status_after_license : nil)
  end

  def record(event, sales_quote, **metadata)
    account.billing_events.create!(event: event, sales_quote: sales_quote, metadata: metadata.compact)
  end
end
