require 'rails_helper'

RSpec.describe Conversations::Visibility do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:ai_user) { create(:user, account: account, role: :agent) }
  let!(:mine) { create(:conversation, account: account, inbox: inbox, assignee: agent) }
  let!(:unassigned) { create(:conversation, account: account, inbox: inbox) }
  let!(:others) { create(:conversation, account: account, inbox: inbox, assignee: other_agent) }
  let!(:with_ai) { create(:conversation, account: account, inbox: inbox) }
  let!(:elsewhere) { create(:conversation, account: account, inbox: other_inbox) }

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    InstallationConfig.where(name: 'SECRETARY_AI_USER_ID').first_or_create!(value: ai_user.id.to_s, locked: false)
    with_ai.update_column(:assignee_id, ai_user.id) # rubocop:disable Rails/SkipsModelValidations
  end

  def membership(user)
    account.account_users.find_by(user: user)
  end

  def give_profile(user, base_role: :agent, **permissions)
    permissions = permissions.transform_keys { |key| "conversations.#{key}" }
    profile = create(:access_profile, account: account, base_role: base_role, permissions: permissions)
    membership(user).update!(access_profile: profile)
  end

  def listed(user)
    Conversations::PermissionFilterService.new(account.conversations, user, account).perform
  end

  def visible?(user, conversation)
    described_class.new(membership(user).reload).visible?(conversation)
  end

  it 'keeps a member without a profile as today' do
    expect(listed(agent)).to contain_exactly(mine, unassigned, others, with_ai)
    expect(visible?(agent, others)).to be(true)
    expect(visible?(agent, elsewhere)).to be(false)
  end

  it 'leaves out the conversations of other agents and the AI when view_others is off' do
    give_profile(agent, view_others: false)

    expect(listed(agent)).to contain_exactly(mine, unassigned)
    expect(visible?(agent, others)).to be(false)
    expect(visible?(agent, unassigned)).to be(true)
  end

  it 'leaves out the unassigned conversations when view_unassigned is off' do
    give_profile(agent, view_unassigned: false)

    expect(listed(agent)).to contain_exactly(mine, others, with_ai)
    expect(visible?(agent, unassigned)).to be(false)
  end

  it 'hides the conversations held by the AI until a human takes them' do
    give_profile(agent, view_ai: false)

    expect(listed(agent)).to contain_exactly(mine, unassigned, others)
    expect(visible?(agent, with_ai)).to be(false)

    with_ai.update_column(:assignee_id, other_agent.id) # rubocop:disable Rails/SkipsModelValidations
    expect(listed(agent)).to include(with_ai)
    expect(visible?(agent, with_ai.reload)).to be(true)
  end

  it 'keeps the conversations where the member was mentioned or takes part' do
    give_profile(agent, view_others: false, view_unassigned: false)
    create(:mention, user: agent, conversation: others, account: account)
    create(:conversation_participant, user: agent, conversation: unassigned, account: account)

    expect(listed(agent)).to contain_exactly(mine, others, unassigned)
    expect(visible?(agent, others)).to be(true)
  end

  it 'restricts a manager to her inboxes when all_inboxes is off' do
    manager = create(:user, account: account, role: :manager)
    create(:inbox_member, user: manager, inbox: inbox)

    expect(listed(manager)).to include(elsewhere)

    give_profile(manager, base_role: :manager, all_inboxes: false)

    expect(listed(manager)).not_to include(elsewhere)
    expect(visible?(manager, elsewhere)).to be(false)
    expect(visible?(manager, others)).to be(true)
  end

  it 'never restricts administrators or the AI user' do
    admin = create(:user, account: account, role: :administrator)
    account.update!(hide_agent_unassigned_tab: true)

    expect(listed(admin)).to contain_exactly(mine, unassigned, others, with_ai, elsewhere)
    create(:inbox_member, user: ai_user, inbox: inbox)
    expect(listed(ai_user)).to contain_exactly(mine, unassigned, others, with_ai)
  end

  context 'with the Super Admin tab toggles (members without a profile)' do
    it 'keeps an agent on her own conversations when the unassigned tab is hidden' do
      account.update!(hide_agent_unassigned_tab: true)

      expect(listed(agent)).to contain_exactly(mine)
    end

    it 'keeps her own and the unassigned ones when only the all tab is hidden' do
      account.update!(hide_agent_all_tab: true)

      expect(listed(agent)).to contain_exactly(mine, unassigned)
    end

    it 'does not restrict managers' do
      manager = create(:user, account: account, role: :manager)
      account.update!(hide_agent_unassigned_tab: true)

      expect(listed(manager)).to include(mine, unassigned, others, with_ai)
    end

    it 'lets a profile open what the toggle hides' do
      account.update!(hide_agent_unassigned_tab: true)
      give_profile(agent, view_unassigned: true, view_others: true)

      expect(listed(agent)).to contain_exactly(mine, unassigned, others, with_ai)
    end
  end
end
