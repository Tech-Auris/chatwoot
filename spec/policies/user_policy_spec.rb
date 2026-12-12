# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UserPolicy, type: :policy do
  subject(:user_policy) { described_class }

  let(:account) { create(:account) }

  let(:administrator) { create(:user, :administrator, account: account) }
  let(:agent) { create(:user, account: account) }
  let(:user) { create(:user, account: account) }
  let(:administrator_context) { { user: administrator, account: account, account_user: account.account_users.first } }
  let(:agent_context) { { user: agent, account: account, account_user: account.account_users.first } }

  permissions :create?, :update?, :destroy? do
    context 'when administrator' do
      it { expect(user_policy).to permit(administrator_context, user) }
    end

    context 'when agent' do
      it { expect(user_policy).not_to permit(agent_context, user) }
    end
  end

  context 'when manager' do
    let(:manager) { create(:user, account: account, role: :manager) }
    let(:manager_context) { { user: manager, account: account, account_user: manager.account_users.first } }

    permissions :create? do
      it { expect(user_policy).to permit(manager_context, User) }
    end

    permissions :update?, :destroy?, :memberships? do
      it { expect(user_policy).to permit(manager_context, user) }
      it { expect(user_policy).not_to permit(manager_context, administrator) }
    end

    permissions :bulk_create? do
      it { expect(user_policy).not_to permit(manager_context, User) }
    end
  end

  permissions :index? do
    context 'when administrator' do
      it { expect(user_policy).to permit(administrator_context, user) }
    end

    context 'when agent' do
      it { expect(user_policy).to permit(agent_context, user) }
    end
  end
end
