require 'rails_helper'

RSpec.describe 'Super Admin secretary confirmations', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp Recepção') }
  let!(:confirmation) { create(:secretary_confirmation, account: account, inbox_id: inbox.id.to_s, calendar_id: 'agenda-da-conta') }

  before { sign_in(super_admin, scope: :super_admin) }

  def create_row(attributes)
    post '/super_admin/secretary_confirmations', params: {
      secretary_confirmation: { account_id: account.id, versao_workflow: '5.1', inbox_id: inbox.id, calendar_id: 'nova', message: 'Olá {{nome}}' }
        .merge(attributes)
    }
  end

  it "lists an account's reminder settings with the inbox name" do
    create(:secretary_confirmation, calendar_id: 'agenda-de-outra-conta')

    get '/super_admin/secretary_confirmations', params: { search: "account:#{account.id}" }

    expect(response.body).to include('agenda-da-conta', "WhatsApp Recepção (##{inbox.id})", 'V5.1 (atual)', 'Caixa De Entrada')
    expect(response.body).not_to include('agenda-de-outra-conta')
  end

  it 'shows a row with pt-BR labels and the inbox name' do
    get "/super_admin/secretary_confirmations/#{confirmation.id}"

    expect(response.body).to include('24h antes (véspera)', "WhatsApp Recepção (##{inbox.id})", 'Sem lembrete')
  end

  it 'opens a new row on V5.1, with the reminder variables' do
    get '/super_admin/secretary_confirmations/new'

    expect(response.body).to include('Nova confirmação da secretária', '<option selected="selected" value="5.1">V5.1 (atual)</option>',
                                     'Sem lembrete', '{{profissional}}', 'Lembretes (preencha ao menos um)')
  end

  it 'creates a row, V2 meaning a NULL version' do
    create_row(versao_workflow: '', message_2h: '')

    expect(account.secretary_confirmations.find_by(calendar_id: 'nova'))
      .to have_attributes(versao_workflow: nil, inbox_id: inbox.id.to_s, message: 'Olá {{nome}}')
  end

  it 'refuses an inbox of another account' do
    expect { create_row(inbox_id: create(:inbox).id) }.not_to change(SecretaryConfirmation, :count)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include('não é uma caixa de entrada desta conta')
  end

  it 'refuses an unknown variable, showing the suggestion on the field' do
    expect { create_row(message_2h: 'Até já com {{profisional}}') }.not_to change(SecretaryConfirmation, :count)

    expect(response.body).to include('usa a variável desconhecida {{profisional}}. Você quis dizer {{profissional}}?')
  end

  it 'refuses a row without reminders' do
    expect { create_row(message: '') }.not_to change(SecretaryConfirmation, :count)

    expect(response.body).to include('Preencha ao menos um lembrete')
  end

  it 'edits a row' do
    patch "/super_admin/secretary_confirmations/#{confirmation.id}", params: { secretary_confirmation: { message_30m: 'Em 30 minutos' } }

    expect(confirmation.reload.message_30m).to eq('Em 30 minutos')
  end

  it 'edits a legacy row without touching its out-of-list values' do
    confirmation.update!(versao_workflow: '51', inbox_id: '999999')

    get "/super_admin/secretary_confirmations/#{confirmation.id}/edit"
    expect(response.body).to include('51 (valor atual, fora da lista)', '#999999 (valor atual, fora da lista)')

    patch "/super_admin/secretary_confirmations/#{confirmation.id}",
          params: { secretary_confirmation: { versao_workflow: '51', inbox_id: '999999', calendar_id: 'outra' } }
    expect(confirmation.reload).to have_attributes(calendar_id: 'outra', versao_workflow: '51')
  end
end
