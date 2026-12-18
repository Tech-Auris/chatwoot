require 'rails_helper'

RSpec.describe 'Proposals API', type: :request do
  let(:account) { create(:account, erp_enabled: true, internal_onboarding_migrated: true, management_menu_enabled: true) }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit, name: 'Clareamento', price_state: 'amount', base_price_cents: 50_000) }
  let(:contact) { create(:contact, account: account, phone_number: '+5511987654321') }
  let(:patient) { create(:patient, account: account, contact: contact, full_name: 'Maria Souza') }

  def create_quote(**overrides)
    post "#{base}/quotes", params: {
      clinic_unit_id: unit.id, patient_id: patient.id, discount_kind: 'percent', discount_percent: 10, installments_count: 3,
      suggested_method: 'card', items_attributes: [{ clinic_procedure_id: procedure.id, quantity: 2, unit_amount_cents: 45_000 }]
    }.merge(overrides), headers: headers, as: :json
    response.parsed_body['payload']
  end

  it 'creates a proposal with its totals, installments and history' do
    quote = create_quote

    expect(response).to have_http_status(:ok)
    expect(quote).to include('display_number' => 'P-0001', 'status' => 'draft', 'subtotal_cents' => 90_000, 'discount_cents' => 9_000,
                             'total_cents' => 81_000, 'installments' => [27_000, 27_000, 27_000])
    expect(quote['items'].first).to include('name' => 'Clareamento', 'unit_amount_cents' => 45_000)
    expect(quote['events'].first).to include('event' => 'created', 'actor_name' => agent.name)
  end

  it 'lists the proposals by status and contact' do
    create_quote
    create(:quote, account: account, status: :approved)

    get "#{base}/quotes", params: { status: 'draft', contact_id: contact.id }, headers: headers, as: :json

    expect(response.parsed_body['payload'].pluck('display_number')).to eq(['P-0001'])
  end

  it 'suggests the professional price, else the base price of the procedure' do
    professional = create(:professional, account: account)
    link = create(:professional_unit, professional: professional, clinic_unit: unit)
    ProfessionalPrice.create!(professional_unit: link, clinic_procedure: procedure, price_state: 'amount', amount_cents: 42_000)

    get "#{base}/quotes/suggested_price", params: { clinic_procedure_id: procedure.id, professional_id: professional.id }, headers: headers
    expect(response.parsed_body['payload']).to eq('state' => 'amount', 'amount_cents' => 42_000)

    get "#{base}/quotes/suggested_price", params: { clinic_procedure_id: procedure.id }, headers: headers
    expect(response.parsed_body['payload']).to eq('state' => 'amount', 'amount_cents' => 50_000)
  end

  describe 'sending' do
    let(:inbox) { create(:inbox, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    it 'posts the link in the conversation and marks it sent' do
      quote = create_quote

      post "#{base}/quotes/#{quote['id']}/send", params: { conversation_id: conversation.id }, headers: headers, as: :json

      expect(response.parsed_body['payload']).to include('status' => 'sent', 'conversation_id' => conversation.id)
      message = conversation.messages.outgoing.last
      expect(message.content).to include('/q/', 'P-0001')
      expect(message.sender).to eq(agent)
    end

    it 'answers with the link to copy outside the 24h window, and copying marks it sent' do
      quote = create_quote
      allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(false) # rubocop:disable RSpec/AnyInstance

      post "#{base}/quotes/#{quote['id']}/send", params: { conversation_id: conversation.id }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['public_url']).to include('/q/')

      post "#{base}/quotes/#{quote['id']}/send", params: { copy_link: true }, headers: headers, as: :json
      expect(response.parsed_body['payload']['status']).to eq('sent')
      expect(response.parsed_body['payload']['events'].last['event']).to eq('link_copied')
    end
  end

  it 'moves the status by hand and refuses editing once approved' do
    quote = create_quote

    post "#{base}/quotes/#{quote['id']}/approve", headers: headers, as: :json
    expect(response.parsed_body['payload']).to include('status' => 'approved', 'approved_via' => 'staff')

    patch "#{base}/quotes/#{quote['id']}", params: { notes: 'x' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post "#{base}/quotes/#{quote['id']}/execute", headers: headers, as: :json
    expect(response.parsed_body['payload']['status']).to eq('executed')
  end

  it 'is closed on the Free plan and to the professional login' do
    doctor = create(:user, account: account, role: :professional)
    get "#{base}/quotes", headers: doctor.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)

    account.update!(erp_enabled: false)
    get "#{base}/quotes", headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
