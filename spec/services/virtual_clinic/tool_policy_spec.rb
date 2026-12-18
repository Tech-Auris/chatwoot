require 'rails_helper'

RSpec.describe VirtualClinic::ToolPolicy do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:policy) { described_class.new(account: account, user: agent) }

  it 'only knows allowlisted tools, never an admin one' do
    expect(described_class.known?('funil_resumo')).to be(true)
    expect(described_class.known?('admin_salvar_prompt')).to be(false)
    expect(described_class.known?('executar_sql')).to be(false)
    expect(described_class.catalog.pluck(:key)).not_to include(match(/admin/))
  end

  it 'gives only the tools of the skill the person may use' do
    profile = create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    expect(policy.permit(%w[funil_resumo buscar_contato admin_buscar_conta])).to eq(%w[funil_resumo])
  end

  it 'logs a refused tool' do
    expect { policy.check!('admin_buscar_conta') }.to raise_error(described_class::Refused)

    expect(account.virtual_clinic_audit_logs.last).to have_attributes(action: 'tool_refused', refused: true, user_id: agent.id)
  end
end
