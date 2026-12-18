json.payload do
  json.array! @contacts do |contact|
    conversation = @conversations[contact.id]
    accessible = conversation.present? && @accessible_conversation_ids.include?(conversation.id)
    json.type 'contact'
    json.id contact.id
    json.name contact.name
    json.phone_number contact.phone_number
    json.email contact.email
    json.funnel_stage conversation&.funnel_stage&.name
    json.funnel_stage_color conversation&.funnel_stage&.color
    json.origem conversation&.origem
    json.labels accessible ? conversation.cached_label_list_array : []
    json.inbox_name accessible ? conversation.inbox.name : nil
    json.loss_reason accessible ? conversation.loss_reason&.name : nil
    json.conversation_id conversation&.display_id
    json.conversation_display_id conversation&.display_id
    json.conversation_inbox_id conversation&.inbox_id
    json.conversation_accessible accessible
    json.conversation_source(conversation && (@segment_conversations.key?(contact.id) ? 'segment' : 'latest'))
  end
end
json.meta do
  json.current_page @contacts.current_page
  json.total_pages @contacts.total_pages
  json.total_count @contacts.total_count
end
