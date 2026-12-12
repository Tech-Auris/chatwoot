require 'rails_helper'

describe AccountAgentAssigneeTabs do
  let(:account) { create(:account) }

  it 'stores the toggles in the settings' do
    account.update!(hide_agent_unassigned_tab: false, hide_agent_all_tab: true)

    expect(account.reload.settings).to include('hide_agent_unassigned_tab' => false, 'hide_agent_all_tab' => true)
    expect(account).to be_hides_agent_assignee_tabs
  end

  it 'hides the all tab whenever the unassigned tab is hidden' do
    account.update!(hide_agent_unassigned_tab: true, hide_agent_all_tab: false)

    expect(account.reload.hide_agent_all_tab).to be(true)
  end

  it 'leaves both tabs visible by default' do
    expect(account).not_to be_hides_agent_assignee_tabs
  end

  it 'rejects non-boolean values' do
    account.settings = { hide_agent_unassigned_tab: 'maybe' }

    expect(account).not_to be_valid
  end
end
