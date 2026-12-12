# The AI only stays on for an account billed for tokens that has a way to pay
# them (Billing::TokenPaymentMethod: a saved card or the boleto allowed by the
# finance team). Without one, the account is warned (e-mail, WhatsApp and the
# platform bar) and has PAYMENT_MISSING_DAYS to register it; then the AI is
# turned off (Billing::DelinquencyLadder `token_payment_missing`) until it is.
#
# Off until the key in Super Admin → Settings → Commercial is on
# (TOKEN_PAYMENT_METHOD_REQUIRED): before turning it on, the finance team
# reviews who would be warned (`.missing`, rake billing:token_payment_missing
# and the filter in Financeiro → Vínculos). Turning it off lets go of every
# account it holds. Accounts with token billing off are left out.
class Billing::TokenPaymentRequirement
  CONFIG_KEY = 'TOKEN_PAYMENT_METHOD_REQUIRED'.freeze
  HOLD_REASON = 'token_payment_missing'.freeze

  def self.enabled?
    ActiveModel::Type::Boolean.new.cast(GlobalConfigService.load(CONFIG_KEY, false)) || false
  end

  # The AI is on, the account is billed for tokens and has no way to pay them.
  def self.missing
    Account.where(token_billing_enabled: true, token_payment_method: :none, status: Billing::DelinquencyLadder::AI_ON_STATUSES)
  end

  def perform(today = Billing::TokenNoticeMessageBuilder.local_date(Time.current))
    let_go_of_settled
    return unless self.class.enabled?

    self.class.missing.find_each do |account|
      check(account, today)
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: account).capture_exception
    end
  end

  private

  def check(account, today)
    if account.token_payment_missing_since.nil?
      account.update!(token_payment_missing_since: Time.current)
      account.billing_events.create!(event: 'token_payment_missing_started', metadata: {})
      notify(account, 'token_payment_missing')
    elsif Billing::TokenNoticeMessageBuilder.payment_missing_ai_off_on(account) <= today
      notify(account, 'token_payment_missing_ai_disabled') if Billing::DelinquencyLadder.new(account).hold!(HOLD_REASON)
    end
  end

  # The count stops (and the AI comes back) for whoever no longer has to
  # register a payment method — or for everyone, with the key off.
  def let_go_of_settled
    counting = Account.where.not(token_payment_missing_since: nil).or(Account.where('? = ANY(billing_ai_hold_reasons)', HOLD_REASON))
    counting = counting.where.not(token_payment_method: :none).or(counting.where(token_billing_enabled: false)) if self.class.enabled?
    counting.find_each do |account|
      account.update!(token_payment_missing_since: nil)
      Billing::DelinquencyLadder.new(account).release!(HOLD_REASON)
    end
  end

  def notify(account, kind)
    Billing::TokenNoticeJob.perform_later(account.id, kind, account.token_payment_missing_since.iso8601)
  end
end
