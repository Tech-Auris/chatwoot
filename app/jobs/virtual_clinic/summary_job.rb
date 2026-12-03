# Every hour: Helena's and Luciano's summaries due now (each person's daily, weekly and
# monthly choices at their hour, in the clinic's time zone). Only
# administrators and managers whose access profile lets them talk to that
# teammate get them, and only while the clinic keeps that teammate on.
class VirtualClinic::SummaryJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.where(virtual_clinic_enabled: true).find_each do |account|
      now = Time.current.in_time_zone(account.reporting_timezone.presence || 'America/Sao_Paulo')
      I18n.with_locale(account.locale) { send_due(account, now) }
    end
  end

  private

  def send_due(account, now)
    managers = account.account_users.where(role: %i[administrator manager]).select(:user_id)
    personas = VirtualClinic::Persona.all(account: account).select(&:enabled?).map(&:key)
    account.virtual_clinic_summaries.where(hour: now.hour, user_id: managers, persona: personas).includes(:user, :account).find_each do |summary|
      next unless FeatureAccess.new(account).allows?(account.account_users.find_by(user: summary.user), "ai_team.#{summary.persona}")

      summary.due_periods(now).each { |period| VirtualClinic::SummarySender.new(summary, period, now).perform }
    end
  end
end
