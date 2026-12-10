require 'rails_helper'

RSpec.describe TicketPolicy, type: :policy do
  subject { described_class }

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:manager) { create(:user, account: account, role: :administrator) }
  let(:outsider) { create(:user) }
  let(:ticket) { create(:ticket, account: account, user: agent) }

  def ctx_for(user)
    account_user = user.account_users.find_by(account_id: account.id)
    { user: user, account: account, account_user: account_user }
  end

  permissions :create? do
    it 'allows agents and administrators of the account' do
      expect(subject).to permit(ctx_for(agent), Ticket)
      expect(subject).to permit(ctx_for(manager), Ticket)
    end

    it 'denies users with no seat on the account' do
      expect(subject).not_to permit(ctx_for(outsider), Ticket)
    end
  end

  permissions :show? do
    it 'lets administrators view any ticket in their account' do
      expect(subject).to permit(ctx_for(manager), ticket)
    end

    it 'lets an agent view their own ticket' do
      expect(subject).to permit(ctx_for(agent), ticket)
    end

    it 'hides other agents tickets from an agent (no leak of existence)' do
      other_ticket = create(:ticket, account: account, user: other_agent)
      expect(subject).not_to permit(ctx_for(agent), other_ticket)
    end
  end

  describe 'Scope' do
    it 'returns everything on the account for administrators' do
      _mine = create(:ticket, account: account, user: agent)
      _theirs = create(:ticket, account: account, user: other_agent)

      resolved = described_class::Scope.new(ctx_for(manager), Ticket).resolve
      expect(resolved.count).to eq(2)
    end

    it 'narrows to the current agent for the agent role' do
      mine = create(:ticket, account: account, user: agent)
      _theirs = create(:ticket, account: account, user: other_agent)

      resolved = described_class::Scope.new(ctx_for(agent), Ticket).resolve
      expect(resolved.pluck(:id)).to eq([mine.id])
    end
  end

  describe 'manager approval' do
    let(:approval_account) { create(:account) }
    let(:approval_agent) { create(:user, account: approval_account, role: :agent) }
    let(:approval_manager) { create(:user, account: approval_account, role: :manager) }
    let(:pending_ticket) { create(:ticket, account: approval_account, user: approval_agent, approval_status: :pending) }

    def context_for(user)
      { user: user, account: approval_account, account_user: approval_account.account_users.find_by(user: user) }
    end

    it 'lets managers approve a pending ticket, but not agents' do
      expect(described_class.new(context_for(approval_manager), pending_ticket).approve?).to be(true)
      expect(described_class.new(context_for(approval_agent), pending_ticket).approve?).to be(false)
    end

    it 'does not let anyone decide a ticket twice' do
      pending_ticket.update!(approval_status: :approved, approved_by: approval_manager)

      expect(described_class.new(context_for(approval_manager), pending_ticket).reject?).to be(false)
    end

    it 'keeps agents from commenting only while the account requires approval' do
      expect(described_class.new(context_for(approval_agent), pending_ticket).add_comment?).to be(true)

      approval_account.update!(ticket_approval_required: true)
      expect(described_class.new(context_for(approval_agent), pending_ticket).add_comment?).to be(false)
      expect(described_class.new(context_for(approval_manager), pending_ticket).add_comment?).to be(true)
    end
  end
end
