class ActionCableBroadcastJob < ApplicationJob
  queue_as :critical
  include Events::Types

  CONVERSATION_UPDATE_EVENTS = [
    CONVERSATION_READ,
    CONVERSATION_UPDATED,
    TEAM_CHANGED,
    ASSIGNEE_CHANGED,
    CONVERSATION_STATUS_CHANGED
  ].freeze

  def perform(members, event_name, data)
    return if members.blank?

    broadcast_data = prepare_broadcast_data(event_name, data)
    broadcast_to_members(members, event_name, broadcast_data)
  end

  private

  # Ensures that only the latest available data is sent to prevent UI issues
  # caused by out-of-order events during high-traffic periods. This prevents
  # the conversation job from processing outdated data.
  def prepare_broadcast_data(event_name, data)
    return data unless CONVERSATION_UPDATE_EVENTS.include?(event_name)

    account = Account.find(data[:account_id])
    conversation = account.conversations.find_by!(display_id: data[:id])
    fresh_data = conversation.push_event_data.merge(account_id: data[:account_id])
    # The refreshed payload comes from the conversation row; transient per-event
    # metadata set by the listener (eg. `source: 'reaction_toggle'` so the
    # frontend skips SCROLL_TO_MESSAGE) lives only on the original `data` hash,
    # so carry it forward explicitly.
    fresh_data[:event_metadata] = data[:event_metadata] if data[:event_metadata].present?
    fresh_data
  end

  def broadcast_to_members(members, event_name, broadcast_data)
    deliveries(members, broadcast_data).each do |member, data|
      ActionCable.server.broadcast(
        member,
        {
          event: event_name,
          data: data
        }
      )
    end
  end

  # The recipient decides what it gets, not whoever triggered the event: restricted users (no
  # `contacts.view_pii`) get the payload with the patient's data masked. They don't subscribe to the
  # account stream, so what goes there reaches them masked on their own token.
  def deliveries(members, data)
    account = Account.find_by(id: data.with_indifferent_access[:account_id]) if data.is_a?(Hash)
    restricted = account ? Contacts::PiiMasker.restricted_tokens(account) : []
    return members.map { |member| [member, data] } if restricted.empty?

    masked_deliveries(members, data, account, restricted)
  end

  def masked_deliveries(members, data, account, restricted)
    masked = Contacts::PiiMasker.new(account).mask(data)
    recipients = members.map { |member| [member, restricted.include?(member) ? masked : data] }
    recipients += restricted.map { |token| [token, masked] } if members.include?("account_#{account.id}")
    recipients.uniq(&:first)
  end
end
