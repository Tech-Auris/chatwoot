# Tells the sales team on WhatsApp that a clinic clicked "Contratar o Prontuário Auris",
# from the commercial inbox (Settings → Commercial, the same one Sales::LeadWhatsappMessenger
# uses) to COMMERCIAL_UPGRADE_NOTIFY_PHONE. Blank phone: nothing is sent.
class PlanUpgrade::NotifyJob < ApplicationJob
  queue_as :default

  PHONE_CONFIG = 'COMMERCIAL_UPGRADE_NOTIFY_PHONE'.freeze

  def perform(event_id)
    phone = GlobalConfigService.load(PHONE_CONFIG, '').to_s.strip
    return if phone.blank?

    event = PlanUpgradeEvent.find(event_id)
    inbox = Account.find(Sales::LeadWhatsappMessenger.account_id).inboxes.find(Sales::LeadWhatsappMessenger.inbox_id)
    Whatsapp::OutboundMessenger.new(inbox: inbox, phone: phone, content: content(event)).perform
  end

  private

  def content(event)
    [
      '🔔 Interesse no Prontuário Auris',
      "Clínica: #{event.account.name} (##{event.account_id})",
      "Quem clicou: #{event.user.name} (#{event.user.email})",
      "Tela: #{I18n.t("plan_upgrade.screens.#{event.screen}", locale: :pt_BR)}",
      "Quando: #{event.created_at.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y %H:%M')}"
    ].join("\n")
  end
end
