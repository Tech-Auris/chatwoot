require 'rails_helper'

describe Conversations::AgentAssigneeTabsFilterService do
  subject(:visible) { described_class.new(account.conversations, user, account).perform }

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:mine) { create(:conversation, account: account, inbox: inbox, assignee: agent) }
  let!(:unassigned) { create(:conversation, account: account, inbox: inbox) }
  let!(:others) { create(:conversation, account: account, inbox: inbox, assignee: other_agent) }
  let(:user) { agent }

  context 'when no toggle is on' do
    it 'keeps every conversation' do
      expect(visible).to contain_exactly(mine, unassigned, others)
    end
  end

  context 'when the unassigned tab is hidden' do
    before { account.update!(hide_agent_unassigned_tab: true) }

    it 'keeps only the conversations assigned to the agent' do
      expect(visible).to contain_exactly(mine)
    end
  end

  context 'when only the all tab is hidden' do
    before { account.update!(hide_agent_all_tab: true) }

    it 'keeps the agent conversations and the unassigned ones' do
      expect(visible).to contain_exactly(mine, unassigned)
    end
  end

  context 'when the user is not a basic agent' do
    before { account.update!(hide_agent_unassigned_tab: true) }

    it 'does not restrict administrators' do
      admin = create(:user, account: account, role: :administrator)

      expect(described_class.new(account.conversations, admin, account).perform).to contain_exactly(mine, unassigned, others)
    end

    it 'does not restrict managers' do
      manager = create(:user, account: account, role: :manager)

      expect(described_class.new(account.conversations, manager, account).perform).to contain_exactly(mine, unassigned, others)
    end

    it 'does not restrict the AI user' do
      InstallationConfig.where(name: 'SECRETARY_AI_USER_ID').first_or_create!(value: other_agent.id.to_s, locked: false)

      expect(described_class.new(account.conversations, other_agent, account).perform).to contain_exactly(mine, unassigned, others)
    end
  end
end
