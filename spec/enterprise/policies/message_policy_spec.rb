require 'rails_helper'

RSpec.describe MessagePolicy, type: :policy do
  subject { described_class }

  let(:account) { create(:account, disable_agent_message_deletion: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:agent_account_user) { agent.account_users.find_by(account: account) }
  let(:message) { create(:message, account: account) }

  permissions :destroy? do
    it 'still allows an agent with a custom role when the account blocks agent message deletion' do
      agent_account_user.update!(custom_role_id: create(:custom_role, account: account, permissions: ['conversation_manage']).id)

      expect(subject).to permit({ user: agent, account: account, account_user: agent_account_user }, message)
    end
  end
end
