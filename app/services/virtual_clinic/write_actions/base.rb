# One write action: its fields (what the model fills and the person may
# edit), what is wrong with the values, what it changes and on whom (for the
# card), who may approve it (the same permission as doing it by hand) and the
# write itself, as the approver.
class VirtualClinic::WriteActions::Base
  CONVERSATION = { 'conversa' => { 'type' => 'integer', 'description' => 'Número da conversa (#).' } }.freeze

  attr_reader :account, :params

  def self.fields
    raise NotImplementedError
  end

  def self.description
    raise NotImplementedError
  end

  def self.editable_fields
    fields.keys - ['conversa']
  end

  def self.schema
    { 'type' => 'object',
      'properties' => fields.merge('motivo' => { 'type' => 'string', 'description' => 'Por que fazer isso, em uma frase.' }),
      'required' => fields.keys + ['motivo'] }
  end

  def initialize(account, params)
    @account = account
    @params = params.to_h.stringify_keys.slice(*self.class.fields.keys)
  end

  # What is wrong, in words, or nil.
  def problem
    I18n.t('virtual_clinic.write_actions.errors.conversation') if conversation.nil?
  end

  def target
    return '' unless conversation

    I18n.t('virtual_clinic.write_actions.target', id: conversation.display_id, name: conversation.contact&.name.to_s)
  end

  def allowed?(account_user)
    return false if account_user.nil? || conversation.nil?

    ConversationPolicy.new(context(account_user), conversation).show?
  end

  protected

  def conversation
    return @conversation if defined?(@conversation)

    @conversation = account.conversations.find_by(display_id: params['conversa'].to_i)
  end

  def context(account_user)
    { user: account_user.user, account: account, account_user: account_user }
  end
end
