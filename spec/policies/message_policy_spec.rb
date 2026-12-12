require 'rails_helper'

RSpec.describe MessagePolicy, type: :policy do
  subject { described_class }

  let(:account) { create(:account) }
  let(:message) { create(:message, account: account) }

  def context_for(role)
    user = create(:user, account: account, role: role)
    { user: user, account: account, account_user: user.account_users.find_by(account: account) }
  end

  permissions :destroy? do
    context 'when the account does not block agent message deletion' do
      it 'allows an agent' do
        expect(subject).to permit(context_for(:agent), message)
      end
    end

    context 'when the account blocks agent message deletion' do
      before { account.update!(disable_agent_message_deletion: true) }

      it 'denies an agent' do
        expect(subject).not_to permit(context_for(:agent), message)
      end

      it 'allows an administrator' do
        expect(subject).to permit(context_for(:administrator), message)
      end

      it 'allows a manager' do
        expect(subject).to permit(context_for(:manager), message)
      end

      it 'allows an agent bot' do
        expect(subject).to permit({ user: create(:agent_bot), account: account, account_user: nil }, message)
      end

      it 'allows an agent whose access profile grants deleting' do
        context = context_for(:agent)
        profile = create(:access_profile, account: account, base_role: :agent, permissions: { 'messages.delete' => true })
        context[:account_user].update!(access_profile: profile)

        expect(subject).to permit(context, message)
      end
    end

    it 'denies a manager whose access profile takes deleting away' do
      context = context_for(:manager)
      profile = create(:access_profile, account: account, base_role: :manager, permissions: { 'messages.delete' => false })
      context[:account_user].update!(access_profile: profile)

      expect(subject).not_to permit(context, message)
    end
  end
end
