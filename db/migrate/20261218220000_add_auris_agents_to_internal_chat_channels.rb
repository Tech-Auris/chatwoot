# Auris Agents in the internal chat channels (T16): which AI teammates are in a
# channel, which teammate wrote a message (`sender_id` stays empty then), and
# the kind of an AI conversation: a person's own chat or the work behind an
# answer in a channel (never listed as the person's chat).
class AddAurisAgentsToInternalChatChannels < ActiveRecord::Migration[7.1]
  def change
    create_table :internal_chat_channel_agents do |t|
      t.references :internal_chat_channel, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :virtual_clinic_agent, null: false, foreign_key: { on_delete: :cascade }
      t.references :added_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :internal_chat_channel_agents, %i[internal_chat_channel_id virtual_clinic_agent_id], unique: true,
                                                                                                   name: 'idx_ic_channel_agents_channel_agent'

    add_column :virtual_clinic_threads, :kind, :integer, default: 0, null: false

    add_reference :internal_chat_messages, :sender_agent, foreign_key: { to_table: :virtual_clinic_agents, on_delete: :nullify }
  end
end
