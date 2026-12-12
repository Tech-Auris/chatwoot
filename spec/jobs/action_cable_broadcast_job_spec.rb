require 'rails_helper'

RSpec.describe ActionCableBroadcastJob do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:members) { ['agent-token'] }
  let(:base_data) { { id: conversation.display_id, account_id: account.id } }

  describe '#perform' do
    context 'when the event is a conversation update' do
      let(:event_name) { 'conversation.updated' }
      let(:data) { base_data.merge(event_metadata: { source: 'reaction_toggle' }) }

      # The job re-fetches `conversation.push_event_data` to drop stale
      # snapshots in race conditions, but transient per-event tags (eg. the
      # `reaction_toggle` source the frontend reads to skip auto-scroll) live
      # only on the original payload — they have to be carried forward.
      it 'preserves event_metadata after refreshing the payload' do
        expect(ActionCable.server).to receive(:broadcast) do |_member, payload|
          expect(payload[:event]).to eq('conversation.updated')
          expect(payload[:data][:event_metadata]).to eq(source: 'reaction_toggle')
          # And the refresh still happened — id comes from the reloaded record.
          expect(payload[:data][:id]).to eq(conversation.display_id)
        end
        described_class.new.perform(members, event_name, data)
      end
    end

    context 'when the event is a conversation update without event_metadata' do
      let(:event_name) { 'conversation.updated' }
      let(:data) { base_data }

      # Regression guard: a missing `event_metadata` must NOT be assigned as `nil`
      # on the refreshed payload. The frontend uses optional chaining today, but
      # locking the absence here protects against a future loosening of the
      # `present?` check on the job side.
      it 'does not inject a nil event_metadata key' do
        expect(ActionCable.server).to receive(:broadcast) do |_member, payload|
          expect(payload[:event]).to eq('conversation.updated')
          expect(payload[:data]).not_to have_key(:event_metadata)
          expect(payload[:data][:id]).to eq(conversation.display_id)
        end
        described_class.new.perform(members, event_name, data)
      end
    end

    context 'when the event is not in the refresh list' do
      let(:event_name) { 'message.created' }
      let(:data) { base_data.merge(event_metadata: { source: 'reaction_toggle' }) }

      it 'broadcasts the original data verbatim' do
        expect(ActionCable.server).to receive(:broadcast) do |member, payload|
          expect(member).to eq('agent-token')
          expect(payload[:event]).to eq('message.created')
          expect(payload[:data]).to eq(data)
        end
        described_class.new.perform(members, event_name, data)
      end
    end
  end

  describe 'patient data for restricted users' do
    let(:restricted) { create(:user, account: account, role: :agent) }
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:contact) { create(:contact, account: account, name: 'Maria Silva', phone_number: '+5511987654321', email: 'maria@example.com') }
    let(:sent) { {} }

    before do
      account.account_users.find_by(user: restricted).update!(
        access_profile: create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
      )
      allow(ActionCable.server).to receive(:broadcast) { |member, payload| sent[member] = payload[:data] }
    end

    it 'sends the masked payload to the restricted member and the full one to the others' do
      described_class.new.perform([restricted.pubsub_token, agent.pubsub_token], 'contact.updated',
                                  contact.push_event_data.merge(account_id: account.id))

      expect(sent[restricted.pubsub_token]).to include(name: 'Maria S.', phone_number: '+55 •• •••••-4321', email: 'm•••••@•••••')
      expect(sent[agent.pubsub_token]).to include(name: 'Maria Silva', phone_number: '+5511987654321')
    end

    it 'delivers account stream events masked on the restricted member own token' do
      described_class.new.perform(["account_#{account.id}"], 'contact.created', contact.push_event_data.merge(account_id: account.id))

      expect(sent["account_#{account.id}"]).to include(name: 'Maria Silva')
      expect(sent[restricted.pubsub_token]).to include(name: 'Maria S.')
    end

    it 'masks conversation updates refreshed from the database' do
      conversation = create(:conversation, account: account, contact: contact)

      described_class.new.perform([restricted.pubsub_token], 'conversation.updated', { id: conversation.display_id, account_id: account.id })

      expect(sent[restricted.pubsub_token][:meta][:sender]).to include(name: 'Maria S.', phone_number: '+55 •• •••••-4321')
    end
  end
end
