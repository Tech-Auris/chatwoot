# The professional login ("Dar acesso" on the professional's Acesso tab, Padrão plan): grants a
# user with the `professional` role, linked to the record (Professional#user), invited by e-mail
# through the agent invite (AgentBuilder: a new user gets the e-mail to create the password).
# Revoking removes the membership, so the login stops working in the account, and keeps the record.
class Professionals::LoginService
  class Error < StandardError; end

  def initialize(professional:, inviter: nil)
    @professional = professional
    @inviter = inviter
  end

  def grant!(email)
    raise Error, I18n.t('errors.professional.already_linked') if @professional.user_id.present?

    ActiveRecord::Base.transaction do
      existing = User.from_email(email)
      raise Error, I18n.t('errors.professional.already_member') if existing && account.account_users.exists?(user_id: existing.id)

      user = AgentBuilder.new(email: email, name: @professional.name, inviter: @inviter, account: account, role: :professional).perform
      @professional.update!(user: user)
    end
  end

  def revoke!
    ActiveRecord::Base.transaction do
      account.account_users.find_by(user_id: @professional.user_id, role: :professional)&.destroy!
      @professional.update!(user: nil)
    end
  end

  private

  def account
    @professional.account
  end
end
