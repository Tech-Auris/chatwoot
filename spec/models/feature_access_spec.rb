require 'rails_helper'

RSpec.describe FeatureAccess do
  let(:account) { create(:account) }
  let!(:administrator) { create(:user, account: account, role: :administrator) }
  let!(:agent) { create(:user, account: account, role: :agent) }
  let!(:manager) { create(:user, account: account, role: :manager) }
  let(:access) { described_class.new(account) }
  let(:agent_membership) { account.account_users.find_by(user: agent) }
  let(:manager_membership) { account.account_users.find_by(user: manager) }
  let(:administrator_membership) { account.account_users.find_by(user: administrator) }

  def stub_capability(agent_default:, manager_default:)
    stub_const('FeatureAccess::CAPABILITIES', {
                 'internal_chat.access' => { group: :modules, agent_default: agent_default, manager_default: manager_default,
                                             grantable_to: %i[agent manager] }
               })
  end

  describe '#allows?' do
    it 'denies a missing membership and a membership of another account' do
      other_account_member = create(:user, account: create(:account), role: :administrator).account_users.first

      expect(access.allows?(nil, 'internal_chat.access')).to be(false)
      expect(access.allows?(other_account_member, 'internal_chat.access')).to be(false)
    end

    it 'gives each role its default and administrators everything' do
      stub_capability(agent_default: false, manager_default: true)

      expect(access.allows?(agent_membership, 'internal_chat.access')).to be(false)
      expect(access.allows?(manager_membership, 'internal_chat.access')).to be(true)
      expect(access.allows?(administrator_membership, 'internal_chat.access')).to be(true)
    end

    it 'never restricts the AI user' do
      allow(Conversation).to receive(:ai_user_id).and_return(agent.id)
      stub_capability(agent_default: false, manager_default: false)

      expect(access.allows?(agent_membership, 'internal_chat.access')).to be(true)
    end

    it 'reproduces the rules of today for members without a profile' do
      expect(access.allows?(agent_membership, 'contacts.export')).to be(false)
      expect(access.allows?(manager_membership, 'contacts.export')).to be(true)
      expect(access.allows?(agent_membership, 'conversations.all_inboxes')).to be(false)
      expect(access.allows?(manager_membership, 'conversations.all_inboxes')).to be(true)
      expect(access.allows?(agent_membership, 'contacts.view_pii')).to be(true)
    end

    it 'follows the account toggles for the defaults they decide' do
      account.update!(hide_agent_all_tab: true)

      expect(access.allows?(agent_membership, 'conversations.view_others')).to be(false)
      expect(access.allows?(manager_membership, 'conversations.view_others')).to be(true)
    end

    it 'fails loudly on a capability nobody registered' do
      expect { access.allows?(agent_membership, 'internal_chat.acess') }.to raise_error(KeyError)
    end

    context 'with an access profile' do
      let(:profile) do
        create(:access_profile, account: account, base_role: :agent,
                                permissions: { 'internal_chat.access' => false, 'contacts.import' => true })
      end

      before { agent_membership.update!(access_profile: profile) }

      it 'applies what the profile turns on or off' do
        expect(access.allows?(agent_membership, 'internal_chat.access')).to be(false)
        expect(access.allows?(agent_membership, 'contacts.import')).to be(true)
      end

      it 'keeps the role default for a capability the profile says nothing about' do
        expect(access.allows?(agent_membership, 'module.funnel')).to be(true)
        expect(access.allows?(agent_membership, 'contacts.delete')).to be(false)
      end

      it 'denies a capability whose requirement is off' do
        profile.update!(permissions: { 'contacts.export' => true, 'contacts.view_pii' => false })

        expect(access.allows?(agent_membership.reload, 'contacts.export')).to be(false)
      end

      it 'ignores a choice beyond the role ceiling' do
        profile.update_column(:permissions, { 'conversations.all_inboxes' => true }) # rubocop:disable Rails/SkipsModelValidations

        expect(access.allows?(agent_membership.reload, 'conversations.all_inboxes')).to be(false)
      end

      it 'stops applying once the member changes role' do
        agent_membership.update!(role: :manager)

        expect(agent_membership.reload.access_profile).to be_nil
        expect(access.allows?(agent_membership, 'internal_chat.access')).to be(true)
      end

      it 'is not overridden by the default profile of the role' do
        account.access_profiles.defaults.find_by(base_role: :agent).update!(permissions: { 'contacts.import' => false })

        expect(described_class.new(account).allows?(agent_membership, 'contacts.import')).to be(true)
      end
    end

    context 'with an edited default profile' do
      before do
        account.access_profiles.defaults.find_by(base_role: :agent).update!(permissions: { 'contacts.export' => true })
      end

      it 'applies it to the members of the role without a profile' do
        expect(access.allows?(agent_membership, 'contacts.export')).to be(true)
        expect(access.allows?(manager_membership, 'contacts.export')).to be(true)
      end

      it 'leaves the other role on its own default profile' do
        account.access_profiles.defaults.find_by(base_role: :manager).update!(permissions: { 'contacts.delete' => false })

        expect(described_class.new(account).allows?(manager_membership, 'contacts.delete')).to be(false)
        expect(described_class.new(account).allows?(agent_membership, 'contacts.delete')).to be(false)
      end
    end
  end

  describe '#users_with' do
    it 'lists only members of the account holding the capability' do
      outsider = create(:user, account: create(:account), role: :administrator)
      stub_capability(agent_default: false, manager_default: false)

      expect(access.users_with('internal_chat.access')).to contain_exactly(administrator)
      expect(access.users_with('internal_chat.access')).not_to include(outsider)
    end

    it 'lists every member when every role holds the capability by default' do
      expect(access.users_with('internal_chat.access')).to contain_exactly(administrator, agent, manager)
    end
  end

  describe 'catalog' do
    it 'gives every capability a group, both defaults and a ceiling' do
      described_class::CAPABILITIES.each do |key, config|
        expect(described_class::GROUPS).to include(config[:group]), key
        expect(config).to include(:agent_default, :manager_default), key
        expect(config[:grantable_to]).to be_present, key
      end
    end

    it 'keeps whatever an agent profile may get within the manager ceiling' do
      described_class::CAPABILITIES.each do |key, config|
        expect(config[:grantable_to]).to include(:manager), key if config[:grantable_to].include?(:agent)
      end
    end

    it 'only requires registered capabilities' do
      described_class::CAPABILITIES.each_value do |config|
        Array(config[:requires]).each { |required| expect(described_class::CAPABILITIES).to have_key(required) }
      end
    end

    it 'leaves out the menus the account did not contract' do
      account.update!(virtual_clinic_enabled: false)
      expect(access.catalog.pluck(:key)).not_to include('module.virtual_clinic')

      account.update!(virtual_clinic_enabled: true)
      expect(described_class.new(account).catalog.pluck(:key)).to include('module.virtual_clinic')
    end

    it 'offers one AI team capability per teammate, only with the Clínica virtual' do
      account.update!(virtual_clinic_enabled: false)
      expect(access.catalog.pluck(:group)).not_to include(:ai_team)

      account.update!(virtual_clinic_enabled: true)
      ai_team = described_class.new(account).catalog.select { |item| item[:group] == :ai_team }
      expect(ai_team.pluck(:key)).to eq(VirtualClinic::Persona::KEYS.map { |persona| "ai_team.#{persona}" })
      expect(ai_team.pluck(:defaults).uniq).to eq([{ 'agent' => false, 'manager' => true }])
      expect(ai_team.pluck(:requires).uniq).to eq([%w[module.virtual_clinic]])
    end
  end
end
