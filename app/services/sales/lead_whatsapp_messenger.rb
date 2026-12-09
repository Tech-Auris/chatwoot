# Sends a message to a proposal's lead on WhatsApp, through the inbox set in
# Settings → Commercial (the main seller's number), with
# Whatsapp::OutboundMessenger.
#
# The phone comes from the ClickUp deal at send time, so a number corrected
# there after the proposal was built is the one used; the proposal's copy is
# the fallback when ClickUp can't be reached.
class Sales::LeadWhatsappMessenger
  class NotConfigured < StandardError; end
  class MissingPhone < StandardError; end

  DEFAULT_ACCOUNT_ID = 1
  DEFAULT_INBOX_ID = 385

  pattr_initialize [:quote!, :content!]

  def self.account_id
    (GlobalConfigService.load('COMMERCIAL_WHATSAPP_ACCOUNT_ID', nil).presence || DEFAULT_ACCOUNT_ID).to_i
  end

  def self.inbox_id
    (GlobalConfigService.load('COMMERCIAL_WHATSAPP_INBOX_ID', nil).presence || DEFAULT_INBOX_ID).to_i
  end

  def perform
    inbox
    phone = clickup_phone.presence || quote.prospect_phone
    raise MissingPhone, 'O lead não tem telefone no ClickUp nem na proposta' if Whatsapp::OutboundMessenger.normalize(phone).blank?

    Whatsapp::OutboundMessenger.new(inbox: inbox, phone: phone, name: quote.prospect_name, content: content).perform
  end

  private

  def inbox
    @inbox ||= Account.find_by(id: self.class.account_id)&.inboxes&.find_by(id: self.class.inbox_id) ||
               raise(NotConfigured, 'Configure a conta e a caixa em Settings → Commercial')
  end

  def clickup_phone
    Sales::ClickupProspectSearchService.new.find(quote.clickup_task_id)&.dig(:phone)
  rescue StandardError => e
    Rails.logger.warn("[Sales::LeadWhatsappMessenger] ClickUp phone lookup failed for quote #{quote.id}: #{e.message}")
    nil
  end
end
