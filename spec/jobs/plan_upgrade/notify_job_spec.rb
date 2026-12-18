require 'rails_helper'

RSpec.describe PlanUpgrade::NotifyJob do
  let(:clinic) { create(:account, name: 'Clínica Teste') }
  let(:user) { create(:user, account: clinic, name: 'Ana Recepção', email: 'ana@clinica.test') }
  let(:commercial) { create(:account) }
  let(:inbox) { create(:inbox, account: commercial) }
  let(:event) do
    PlanUpgradeEvent.create!(account: clinic, user: user, kind: :contract_click, screen: 'agenda_new',
                             created_at: Time.zone.parse('2026-12-16T15:30:00Z'))
  end
  let(:messenger) { instance_double(Whatsapp::OutboundMessenger, perform: nil) }

  before do
    GlobalConfig.clear_cache
    allow(Sales::LeadWhatsappMessenger).to receive_messages(account_id: commercial.id, inbox_id: inbox.id)
    allow(Whatsapp::OutboundMessenger).to receive(:new).and_return(messenger)
  end

  it 'sends the clinic, who clicked, the screen and the time to the configured phone' do
    create(:installation_config, name: 'COMMERCIAL_UPGRADE_NOTIFY_PHONE', value: '11999990000')

    described_class.perform_now(event.id)

    expect(Whatsapp::OutboundMessenger).to have_received(:new).with(
      inbox: inbox, phone: '11999990000',
      content: "🔔 Interesse no Prontuário Auris\nClínica: Clínica Teste (##{clinic.id})\nQuem clicou: Ana Recepção (ana@clinica.test)\n" \
               "Tela: Agenda › Novo agendamento\nQuando: 16/12/2026 12:30"
    )
    expect(messenger).to have_received(:perform)
  end

  it 'sends nothing without a phone configured' do
    described_class.perform_now(event.id)

    expect(Whatsapp::OutboundMessenger).not_to have_received(:new)
  end
end
