# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ContactPolicy, type: :policy do
  subject(:contact_policy) { described_class }

  let(:account) { create(:account) }

  let(:administrator) { create(:user, :administrator, account: account) }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:agent) { create(:user, account: account) }
  let(:contact) { create(:contact) }

  let(:administrator_context) do
    { user: administrator, account: account, account_user: administrator.account_users.find_by(account: account) }
  end
  let(:manager_context) do
    { user: manager, account: account, account_user: manager.account_users.find_by(account: account) }
  end
  let(:agent_context) do
    { user: agent, account: account, account_user: agent.account_users.find_by(account: account) }
  end

  permissions :index?, :show?, :update? do
    context 'when administrator' do
      it { expect(contact_policy).to permit(administrator_context, contact) }
    end

    context 'when agent' do
      it { expect(contact_policy).to permit(agent_context, contact) }
    end
  end

  permissions :create? do
    context 'when administrator' do
      it { expect(contact_policy).to permit(administrator_context, contact) }
    end

    context 'when agent' do
      it { expect(contact_policy).to permit(agent_context, contact) }
    end
  end

  # The manager runs the contact base day to day; an agent moving the whole
  # list in or out is not part of the job, and the screen no longer offers it.
  permissions :export?, :export_download?, :import? do
    context 'when administrator' do
      it { expect(contact_policy).to permit(administrator_context, contact) }
    end

    context 'when manager' do
      it { expect(contact_policy).to permit(manager_context, contact) }
    end

    context 'when agent' do
      it { expect(contact_policy).not_to permit(agent_context, contact) }
    end
  end

  permissions :destroy? do
    context 'when administrator' do
      it { expect(contact_policy).to permit(administrator_context, contact) }
    end

    # Managers now share the "delete contact" affordance with administrators —
    # they already own contact CRUD elsewhere and the ops team asked for it.
    context 'when manager' do
      it { expect(contact_policy).to permit(manager_context, contact) }
    end

    context 'when agent' do
      it { expect(contact_policy).not_to permit(agent_context, contact) }
    end

    it 'denies a manager whose profile takes contact deletion away' do
      profile = create(:access_profile, account: account, base_role: :manager, permissions: { 'contacts.delete' => false })
      manager_context[:account_user].update!(access_profile: profile)

      expect(contact_policy).not_to permit(manager_context, contact)
    end
  end

  context 'with an access profile on an agent' do
    def give_profile(permissions)
      profile = create(:access_profile, account: account, base_role: :agent, permissions: permissions)
      agent_context[:account_user].update!(access_profile: profile)
    end

    permissions :import? do
      it 'allows an agent whose profile grants importing' do
        give_profile('contacts.import' => true)

        expect(contact_policy).to permit(agent_context, contact)
      end
    end

    permissions :destroy? do
      it 'allows an agent whose profile grants deleting' do
        give_profile('contacts.delete' => true)

        expect(contact_policy).to permit(agent_context, contact)
      end
    end

    permissions :export?, :export_download? do
      it 'allows an agent whose profile grants exporting' do
        give_profile('contacts.export' => true)

        expect(contact_policy).to permit(agent_context, contact)
      end

      it 'never lets a restricted member export, even with exporting on' do
        give_profile('contacts.export' => true, 'contacts.view_pii' => false)

        expect(contact_policy).not_to permit(agent_context, contact)
      end
    end
  end
end
