# Sends a message from one of our inboxes to a phone number, like the
# dashboard's new-conversation pencil: finds the contact by phone — with and
# without the Brazilian 9th digit, the usual source of duplicates — or creates
# it, reuses the open conversation of that inbox or opens one, and sends.
class Whatsapp::OutboundMessenger
  class MissingPhone < StandardError; end

  pattr_initialize [:inbox!, :phone!, :content!, :name]

  # 55 + DDD + number, from however the phone was typed. Nil when it has no
  # digits.
  def self.normalize(phone)
    digits = phone.to_s.gsub(/\D/, '')
    return if digits.blank?

    [10, 11].include?(digits.length) ? "55#{digits}" : digits
  end

  # 55 + DDD + 9 digits ⇄ 55 + DDD + 8 digits: the same Brazilian mobile
  # written before and after the 9th digit.
  def self.variants(digits)
    variants = [digits]
    if digits.start_with?('55') && digits.length == 13 && digits[4] == '9'
      variants << (digits[0, 4] + digits[5..])
    elsif digits.start_with?('55') && digits.length == 12
      variants << "#{digits[0, 4]}9#{digits[4..]}"
    end
    variants
  end

  def perform
    contact = find_or_create_contact
    contact_inbox = ContactInboxBuilder.new(contact: contact, inbox: inbox, source_id: nil).perform
    conversation = open_conversation(contact_inbox)
    Messages::MessageBuilder.new(nil, conversation, { content: content, message_type: 'outgoing' }).perform
    conversation
  end

  private

  def digits
    @digits ||= self.class.normalize(phone) || raise(MissingPhone, 'Sem telefone')
  end

  def find_or_create_contact
    variants = self.class.variants(digits)
    by_inbox = inbox.contact_inboxes.find_by(source_id: variants)&.contact
    return by_inbox if by_inbox

    inbox.account.contacts.find_by(phone_number: variants.map { |variant| "+#{variant}" }) ||
      inbox.account.contacts.create!(name: name.presence || "+#{digits}", phone_number: "+#{digits}")
  end

  def open_conversation(contact_inbox)
    contact_inbox.conversations.where.not(status: :resolved).order(:created_at).last ||
      ConversationBuilder.new(params: ActionController::Parameters.new({}), contact_inbox: contact_inbox).perform
  end
end
