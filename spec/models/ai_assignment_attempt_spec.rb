require 'rails_helper'

RSpec.describe AiAssignmentAttempt do
  describe '.ia_driven_user?' do
    it 'matches users whose name contains "Auris" (case-insensitive)' do
      expect(described_class.ia_driven_user?(build_stubbed(:user, name: 'IA | Auris'))).to be true
      expect(described_class.ia_driven_user?(build_stubbed(:user, name: 'auris bot'))).to be true
    end

    it 'rejects regular users' do
      expect(described_class.ia_driven_user?(build_stubbed(:user, name: 'Maria'))).to be false
    end

    it 'rejects nil' do
      expect(described_class.ia_driven_user?(nil)).to be false
    end
  end

  describe '.record_for' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }
    let(:team) { create(:team, account: account) }
    let(:ia_user) { create(:user, account: account, name: 'IA | Auris') }
    let(:in_inbox_online) { create(:user, account: account) }
    let(:in_inbox_busy) { create(:user, account: account) }
    let(:in_inbox_offline) { create(:user, account: account) }
    let(:outside_inbox_online) { create(:user, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox) }

    before do
      [in_inbox_online, in_inbox_busy, in_inbox_offline, outside_inbox_online].each do |user|
        create(:team_member, team: team, user: user)
      end
      [in_inbox_online, in_inbox_busy, in_inbox_offline].each { |user| create(:inbox_member, inbox: inbox, user: user) }
      allow(OnlineStatusTracker).to receive(:get_available_users).with(account.id).and_return(
        in_inbox_online.id.to_s => 'online', in_inbox_busy.id.to_s => 'busy', outside_inbox_online.id.to_s => 'online'
      )
      conversation.update!(team: team)
    end

    it 'records who was around in the team and who the auto-assigner could pick' do
      attempt = described_class.record_for(conversation.reload, triggered_by: ia_user)

      expect(attempt.online_user_ids).to contain_exactly(in_inbox_online.id, in_inbox_busy.id, outside_inbox_online.id)
      expect(attempt.eligible_user_ids).to eq([in_inbox_online.id])
    end

    it 'counts offline inbox agents as eligible when the team also assigns to offline members' do
      team.update!(auto_assign_include_offline: true)

      attempt = described_class.record_for(conversation.reload, triggered_by: ia_user)

      expect(attempt.eligible_user_ids).to contain_exactly(in_inbox_online.id, in_inbox_busy.id, in_inbox_offline.id)
    end
  end

  describe '#status_tag' do
    let(:agent) { create(:user) }
    let(:eligible_user_ids) { nil }
    let(:attempt) do
      build_stubbed(:ai_assignment_attempt,
                    agent_assigned_id: agent_assigned_id,
                    online_user_ids: online_user_ids,
                    eligible_user_ids: eligible_user_ids)
    end

    context 'when agent assigned AND agent is in online set' do
      let(:agent_assigned_id) { agent.id }
      let(:online_user_ids) { [agent.id, 999] }

      it { expect(attempt.status_tag).to eq 'assigned_via_team' }
    end

    # Surfaces the suspicious case: IA assigned someone who was offline.
    context 'when agent assigned but NOT in online set' do
      let(:agent_assigned_id) { agent.id }
      let(:online_user_ids) { [] }

      it { expect(attempt.status_tag).to eq 'assigned_via_team_offline' }
    end

    context 'when no agent assigned and nobody online' do
      let(:agent_assigned_id) { nil }
      let(:online_user_ids) { [] }

      it { expect(attempt.status_tag).to eq 'failed_no_online' }
    end

    context 'when no agent assigned but some team members were online' do
      let(:agent_assigned_id) { nil }
      let(:online_user_ids) { [agent.id] }

      # Recorded before eligibility was tracked: keeps the old rule.
      it { expect(attempt.status_tag).to eq 'failed_with_online' }

      context 'when someone could get the conversation in the inbox' do
        let(:eligible_user_ids) { [agent.id] }

        it { expect(attempt.status_tag).to eq 'failed_with_online' }
      end

      context 'when nobody could get the conversation in the inbox' do
        let(:eligible_user_ids) { [] }

        it { expect(attempt.status_tag).to eq 'failed_not_eligible' }
      end
    end
  end
end
