class ContactMergeAction
  include Events::Types
  pattr_initialize [:account!, :base_contact!, :mergee_contact!]

  def perform
    # This case happens when an agent updates a contact email in dashboard,
    # while the contact also update his email via email collect box
    return @base_contact if base_contact.id == mergee_contact.id

    ActiveRecord::Base.transaction do
      validate_contacts
      merge_conversations
      merge_messages
      merge_contact_inboxes
      merge_contact_notes
      merge_patients
      merge_and_remove_mergee_contact
      @base_contact.record_activity('merge', { 'merged_contact' => ["#{@mergee_contact.name} (##{@mergee_contact.id})", nil] })
    end
    @base_contact
  end

  private

  def validate_contacts
    return if belongs_to_account?(@base_contact) && belongs_to_account?(@mergee_contact)

    raise StandardError, 'contact does not belong to the account'
  end

  def belongs_to_account?(contact)
    @account.id == contact.account_id
  end

  def merge_conversations
    Conversation.where(contact_id: @mergee_contact.id).find_each do |conversation|
      conversation.update!(contact_id: @base_contact.id)
    end
  end

  def merge_contact_notes
    Note.where(contact_id: @mergee_contact.id, account_id: @mergee_contact.account_id).find_each do |note|
      note.update!(contact_id: @base_contact.id)
    end
  end

  # The mergee's patient moves to the base contact when it has none; otherwise it stays, unlinked
  # (a contact holds one patient, and deleting the mergee only unlinks it).
  def merge_patients
    return if Patient.exists?(contact_id: @base_contact.id)

    Patient.find_by(contact_id: @mergee_contact.id)&.update!(contact_id: @base_contact.id)
  end

  def merge_messages
    Message.where(sender: @mergee_contact).find_each do |message|
      message.update!(sender: @base_contact)
    end
  end

  def merge_contact_inboxes
    ContactInbox.where(contact_id: @mergee_contact.id).find_each do |contact_inbox|
      contact_inbox.update!(contact_id: @base_contact.id)
    end
  end

  def merge_and_remove_mergee_contact
    mergable_attribute_keys = %w[identifier name email phone_number additional_attributes custom_attributes]
    base_contact_attributes = base_contact.attributes.slice(*mergable_attribute_keys).compact_blank
    mergee_contact_attributes = mergee_contact.attributes.slice(*mergable_attribute_keys).compact_blank

    # attributes in base contact are given preference
    merged_attributes = mergee_contact_attributes.deep_merge(base_contact_attributes)

    @mergee_contact.reload.destroy!
    Rails.configuration.dispatcher.dispatch(CONTACT_MERGED, Time.zone.now, contact: @base_contact,
                                                                           tokens: [@base_contact.contact_inboxes.filter_map(&:pubsub_token)])
    @base_contact.update!(merged_attributes)
  end
end
