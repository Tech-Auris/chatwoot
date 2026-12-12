# Tells the open dashboards of administrators and managers how many alerts
# each AI teammate has open (the "❗" on the map and the menu badge), counting
# only the teammates their access profile lets them talk to (`ai_team.<persona>`).
class VirtualClinic::AlertBroadcast
  def initialize(account, users = nil)
    @account = account
    @users = users || account.account_users.where(role: %i[administrator manager]).includes(:user).map(&:user)
  end

  # The teammates whose alerts this member gets.
  def self.personas(account, user)
    feature_access = FeatureAccess.new(account)
    account_user = account.account_users.find_by(user: user)
    VirtualClinicAlert.personas.keys.select do |persona|
      VirtualClinic::Persona.find!(persona, account: account).enabled? && feature_access.allows?(account_user, "ai_team.#{persona}")
    end
  end

  # Each person counts the team's alerts plus their own (summaries).
  def self.counts(account, user)
    personas = personas(account, user)
    personas.index_with { 0 }.merge(account.virtual_clinic_alerts.open.seen_by(user).where(persona: personas).group(:persona).count)
  end

  def perform
    @users.each do |user|
      ActionCableBroadcastJob.perform_later([user.pubsub_token], 'virtual_clinic.alerts.updated',
                                            { counts: self.class.counts(@account, user), account_id: @account.id })
    end
  end
end
