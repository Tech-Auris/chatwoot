require 'rails_helper'

RSpec.describe AccessProfile do
  let(:account) { create(:account) }

  describe 'default profiles' do
    it 'creates the manager and agent default profiles with every new account, with no choices of their own' do
      expect(account.access_profiles.defaults.pluck(:base_role, :name, :permissions))
        .to contain_exactly(['manager', 'Gerente', {}], ['agent', 'Atendente', {}])
    end

    it 'does not create them twice' do
      expect { described_class.ensure_defaults!(account) }.not_to(change { account.access_profiles.count })
    end

    it 'creates the missing ones for an existing account, renaming one whose name is taken' do
      account.access_profiles.defaults.delete_all
      create(:access_profile, account: account, name: 'gerente')

      described_class.ensure_defaults!(account)

      expect(account.access_profiles.defaults.pluck(:name)).to contain_exactly('Gerente (padrão)', 'Atendente')
    end

    it 'keeps the base role of a default profile' do
      profile = account.access_profiles.defaults.find_by(base_role: :agent)

      expect(profile.update(base_role: :manager)).to be(false)
    end
  end

  describe '#members' do
    let!(:agent) { create(:user, account: account, role: :agent) }
    let!(:other_agent) { create(:user, account: account, role: :agent) }
    let(:default_agent_profile) { account.access_profiles.defaults.find_by(base_role: :agent) }

    it 'covers the members of the role without a profile of their own in a default profile' do
      custom = create(:access_profile, account: account)
      account.account_users.find_by(user: other_agent).update!(access_profile: custom)
      create(:user, account: account, role: :manager)

      expect(default_agent_profile.members.map(&:user)).to eq([agent])
      expect(custom.members.map(&:user)).to eq([other_agent])
    end
  end

  describe '.in_effect?' do
    it 'is false until a member holds a profile or a default profile has choices' do
      expect(described_class.in_effect?(account)).to be(false)

      account.access_profiles.defaults.find_by(base_role: :agent).update!(permissions: { 'contacts.view_pii' => false })

      expect(described_class.in_effect?(account)).to be(true)
    end
  end
end
