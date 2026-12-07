# Who receives a billing notice for an account: the account's sign-up e-mail
# plus its administrators and managers. Auris's own people are left out — the
# user added as administrator to every account the commercial area creates
# (Settings → Commercial), the AI user and any super admin.
module Billing::Recipients
  AURIS_ADMIN_CONFIG = 'COMMERCIAL_ACCOUNT_ADMIN_USER_ID'.freeze

  def self.for(account)
    emails = [account.email_contact] + customer_users(account).pluck(:email)
    emails.compact_blank.map { |email| email.strip.downcase }.uniq
  end

  def self.customer_users(account)
    internal_ids = [GlobalConfigService.load(AURIS_ADMIN_CONFIG, '1'), Conversation.ai_user_id].compact_blank.map(&:to_i)

    account.users.where(account_users: { role: [:administrator, :manager] })
           .where.not(id: internal_ids)
           .where(type: [nil, 'User'])
  end
end
