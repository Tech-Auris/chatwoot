# == Schema Information
#
# Table name: virtual_clinic_messages
#
#  id            :bigint           not null, primary key
#  attachments   :jsonb            not null
#  cached_tokens :integer
#  content       :text
#  cost_usd      :decimal(12, 6)
#  input_tokens  :integer
#  llm_calls     :integer
#  model         :string
#  output_tokens :integer
#  role          :integer          not null
#  status        :integer          default("pending"), not null
#  tool_calls    :jsonb            not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  thread_id     :bigint           not null
#
# Indexes
#
#  index_virtual_clinic_messages_on_thread_id  (thread_id)
#
# Foreign Keys
#
#  fk_rails_...  (thread_id => virtual_clinic_threads.id)
#
class VirtualClinicMessage < ApplicationRecord
  belongs_to :thread, class_name: 'VirtualClinicThread', inverse_of: :messages
  # In a room (T16): the person who wrote it, or the AI teammate that answered.
  belongs_to :author, class_name: 'User', optional: true

  enum :role, { user: 0, assistant: 1 }
  enum :status, { pending: 0, done: 1, failed: 2, cancelled: 3 }

  # The answers that handed this one down (T15), nearest first: one per hop
  # from the person's own conversation.
  def handoff_chain
    chain = []
    message = thread.parent_message
    while message && chain.size <= VirtualClinic::Limits::HANDOFF_DEPTH
      chain << message
      message = message.thread.parent_message
    end
    chain
  end

  # `account_id` is required: the dashboard drops cable events of other accounts.
  def push_event_data
    data = as_json(only: %i[id role status content tool_calls attachments created_at run_id])
           .merge('persona' => agent_key || thread.agent_key, 'account_id' => thread.account_id)
    thread.room? ? data.merge('room_id' => thread_id, 'author' => author&.available_name) : data
  end
end
