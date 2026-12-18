require 'rails_helper'

RSpec.describe 'Audiences API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:base) { "/api/v1/accounts/#{account.id}/audiences" }
  let(:abc_rule) { [{ attribute_key: 'labels', filter_operator: 'equal_to', values: ['abc'], query_operator: nil }] }

  def contact_with_label(label, name: 'Maria')
    contact = create(:contact, account: account, name: name)
    create(:conversation, account: account, inbox: inbox, contact: contact).update_labels([label])
    contact
  end

  def body
    response.parsed_body['payload']
  end

  it 'refuses an unauthenticated request' do
    get base

    expect(response).to have_http_status(:unauthorized)
  end

  describe 'a dynamic audience' do
    it 'is created by an agent with its rule, and counted' do
      contact_with_label('abc')

      post base, params: { name: 'Reativação', kind: 'dynamic', rule: abc_rule, window: { type: 'last_days', days: 30 } },
                 headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:created)
      expect(body).to include('name' => 'Reativação', 'kind' => 'dynamic', 'contacts_count' => 1)
      expect(Audience.last.created_by).to eq(agent)
    end

    it 'reports and drops the conditions it does not accept' do
      rule = [abc_rule.first.merge(query_operator: 'AND'),
              { attribute_key: 'browser_language', filter_operator: 'equal_to', values: ['en'], query_operator: nil }]

      post base, params: { name: 'Do filtro', kind: 'dynamic', source: 'filter', rule: rule },
                 headers: agent.create_new_auth_token, as: :json

      expect(body['ignored_conditions']).to eq(['browser_language'])
      expect(Audience.last.rule.pluck('attribute_key')).to eq(['labels'])
    end

    it 'keeps its rule when only the name changes' do
      audience = create(:audience, account: account, rule: abc_rule.map(&:stringify_keys))

      patch "#{base}/#{audience.id}", params: { name: 'Novo nome' }, headers: agent.create_new_auth_token, as: :json

      expect(audience.reload).to have_attributes(name: 'Novo nome', rule: abc_rule.map(&:stringify_keys))
    end

    it 'freezes into a static audience with its members right now' do
      contact = contact_with_label('abc')
      audience = create(:audience, account: account, rule: abc_rule.map(&:stringify_keys))

      post "#{base}/#{audience.id}/snapshot", params: { name: 'Foto de outubro' }, headers: agent.create_new_auth_token, as: :json

      frozen = Audience.find(body['id'])
      expect(frozen).to have_attributes(kind: 'static', source: 'snapshot', contacts_count: 1)
      expect(frozen.contacts).to contain_exactly(contact)
      expect(audience.events.last).to have_attributes(kind: 'snapshot', user_id: agent.id, contacts_count: 1)
    end

    it 'does not take contacts by hand' do
      audience = create(:audience, account: account)

      post "#{base}/#{audience.id}/add_contacts", params: { contact_ids: [create(:contact, account: account).id] },
                                                  headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe 'a static audience' do
    it 'stores the rule result at creation and then does not change by itself' do
      contact_with_label('abc')

      post base, params: { name: 'Fixo', kind: 'static', source: 'filter', rule: abc_rule }, headers: agent.create_new_auth_token, as: :json
      audience = Audience.find(body['id'])
      contact_with_label('abc', name: 'Depois')

      expect(audience.reload.contacts.count).to eq(1)
    end

    it 'takes and loses contacts by hand' do
      audience = create(:audience, account: account, kind: :static)
      first, second = create_list(:contact, 2, account: account)

      post "#{base}/#{audience.id}/add_contacts", params: { contact_ids: [first.id, second.id] }, headers: agent.create_new_auth_token, as: :json
      post "#{base}/#{audience.id}/remove_contacts", params: { contact_ids: [first.id] }, headers: agent.create_new_auth_token, as: :json

      expect(audience.reload.contacts).to contain_exactly(second)
      expect(body['contacts_count']).to eq(1)
    end

    it 'is created from a spreadsheet' do
      csv = Rack::Test::UploadedFile.new(StringIO.new("name,phone_number\nMaria,+5511987654321\n"), 'text/csv', original_filename: 'lista.csv')

      post "#{base}/import", params: { name: 'Lista importada', file: csv }, headers: agent.create_new_auth_token

      expect(response).to have_http_status(:created)
      expect(Audience.last).to have_attributes(kind: 'static', source: 'csv', contacts_count: 1)
    end
  end

  it 'tells the size of a rule while it is built' do
    contact_with_label('abc')

    post "#{base}/preview", params: { rule: abc_rule }, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body).to include('contacts_count' => 1, 'ignored_conditions' => [])
  end

  describe 'GET /audiences/:id/contacts' do
    let(:lost_rule) do
      [{ 'attribute_key' => 'loss_reason_id', 'filter_operator' => 'equal_to', 'values' => [loss_reason.id], 'query_operator' => nil }]
    end
    let(:loss_reason) { create(:loss_reason, name: "Parou de responder #{SecureRandom.hex(3)}") }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    def contacts_of(audience)
      get "#{base}/#{audience.id}/contacts", headers: agent.create_new_auth_token
      body
    end

    def queries_to_list(audience)
      count = 0
      counter = ->(*) { count += 1 }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { contacts_of(audience) }
      count
    end

    it 'lists the members page by page' do
      contact_with_label('abc', name: 'Maria')
      audience = create(:audience, account: account, rule: abc_rule.map(&:stringify_keys))

      expect(contacts_of(audience).pluck('name')).to eq(['Maria'])
      expect(body.first).to include('labels' => ['abc'], 'inbox_name' => inbox.name, 'conversation_accessible' => true)
      expect(response.parsed_body['meta']['total_count']).to eq(1)
    end

    it 'gives a dynamic audience the conversation that meets its rule, even with a newer one' do
      contact = create(:contact, account: account, name: 'Maria')
      lost = create(:conversation, account: account, inbox: inbox, contact: contact, loss_reason: loss_reason, origem: 'Instagram',
                                   created_at: 3.days.ago)
      create(:conversation, account: account, inbox: inbox, contact: contact)
      audience = create(:audience, account: account, rule: lost_rule)

      expect(contacts_of(audience).first).to include(
        'conversation_display_id' => lost.display_id, 'conversation_id' => lost.display_id, 'conversation_inbox_id' => inbox.id,
        'conversation_source' => 'segment', 'loss_reason' => loss_reason.name, 'origem' => 'Instagram'
      )
    end

    it 'gives a static audience the latest conversation of the contact' do
      contact = create(:contact, account: account, name: 'Maria')
      create(:conversation, account: account, inbox: inbox, contact: contact, created_at: 3.days.ago)
      latest = create(:conversation, account: account, inbox: inbox, contact: contact)
      audience = create(:audience, account: account, kind: :static)
      audience.add_contacts([contact.id])

      expect(contacts_of(audience).first).to include('conversation_display_id' => latest.display_id, 'conversation_source' => 'latest')
    end

    it 'leaves the conversation fields empty for a contact without conversations' do
      audience = create(:audience, account: account, kind: :static)
      audience.add_contacts([create(:contact, account: account).id])

      expect(contacts_of(audience).first).to include('conversation_display_id' => nil, 'conversation_accessible' => false,
                                                     'conversation_source' => nil, 'inbox_name' => nil, 'labels' => [])
    end

    it 'hides inbox, labels and loss reason of a conversation in an inbox the member does not have' do
      other_inbox = create(:inbox, account: account)
      contact = create(:contact, account: account)
      create(:conversation, account: account, inbox: other_inbox, contact: contact, loss_reason: loss_reason).update_labels(['abc'])
      audience = create(:audience, account: account, rule: lost_rule)

      expect(contacts_of(audience).first).to include('conversation_accessible' => false, 'conversation_inbox_id' => other_inbox.id,
                                                     'inbox_name' => nil, 'labels' => [], 'loss_reason' => nil)
    end

    it 'masks the name and phone for a member without access to the patient data' do
      create(:contact, account: account, name: 'Maria Souza', phone_number: '+5511900000001').tap do |contact|
        create(:conversation, account: account, inbox: inbox, contact: contact, loss_reason: loss_reason)
      end
      account.account_users.find_by(user: agent).update!(
        access_profile: create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
      )

      row = contacts_of(create(:audience, account: account, rule: lost_rule)).first
      expect(row['name']).to eq('Maria S.')
      expect(row['phone_number']).not_to eq('+5511900000001')
    end

    it 'keeps the number of queries flat as the page fills up' do
      audience = create(:audience, account: account, rule: lost_rule)
      create(:conversation, account: account, inbox: inbox, contact: create(:contact, account: account), loss_reason: loss_reason)
      contacts_of(audience)
      few = queries_to_list(audience)
      create_list(:contact, 5, account: account).each do |contact|
        create(:conversation, account: account, inbox: create(:inbox, account: account), contact: contact, loss_reason: loss_reason)
      end

      expect(queries_to_list(audience)).to eq(few)
    end
  end

  it 'lists the audiences of the account, filtered by kind' do
    create(:audience, account: account, name: 'Dinâmico')
    create(:audience, account: account, name: 'Fixo', kind: :static)
    create(:audience, account: create(:account), name: 'De outra conta')

    get base, params: { kind: 'static' }, headers: agent.create_new_auth_token

    expect(body.pluck('name')).to eq(['Fixo'])
    expect(response.parsed_body['meta']).to include('downloads_last_30_days' => 0, 'campaigns_last_30_days' => 0)
  end

  it 'shows what was done with an audience' do
    audience = create(:audience, account: account)
    audience.events.create!(kind: :download, user: agent, contacts_count: 12, format: 'csv')

    get "#{base}/#{audience.id}", headers: agent.create_new_auth_token

    expect(body['events'].first).to include('kind' => 'download', 'contacts_count' => 12, 'user_name' => agent.name)
  end

  it 'is deleted' do
    audience = create(:audience, account: account)

    delete "#{base}/#{audience.id}", headers: agent.create_new_auth_token

    expect(Audience.exists?(audience.id)).to be false
  end

  describe 'GET /audiences/:id/campaign_preview' do
    let(:administrator) { create(:user, account: account, role: :administrator) }
    let(:audience) { create(:audience, account: account, rule: abc_rule.map(&:stringify_keys)) }

    it 'tells who the campaign reaches and who stays out' do
      contact_with_label('abc').update!(phone_number: '+5511987654001')
      contact_with_label('abc', name: 'Sem telefone')
      opted_out = contact_with_label('abc', name: 'Opt-out')
      opted_out.update!(phone_number: '+5511987654002')
      opted_out.opt_out!(source: 'meta')

      get "#{base}/#{audience.id}/campaign_preview", headers: administrator.create_new_auth_token

      expect(response.parsed_body).to include('total_count' => 3, 'without_phone_count' => 1, 'opted_out_count' => 1,
                                              'already_received_count' => 0, 'will_receive_count' => 1, 'over_limit' => false)
    end

    it 'is only for administrators and managers' do
      get "#{base}/#{audience.id}/campaign_preview", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'POST /audiences/:id/export' do
    let(:administrator) { create(:user, account: account, role: :administrator) }
    let(:audience) { create(:audience, account: account, rule: abc_rule.map(&:stringify_keys)) }

    it 'downloads the chosen columns and records who downloaded' do
      contact_with_label('abc', name: 'Maria')

      post "#{base}/#{audience.id}/export", params: { columns: %w[name labels inbox] }, headers: administrator.create_new_auth_token, as: :json

      expect(response.headers['Content-Type']).to include('text/csv')
      rows = CSV.parse(response.body.delete_prefix(Audiences::ExportService::BOM))
      expect(rows.first.size).to eq(3)
      expect(rows.second).to eq(['Maria', 'abc', inbox.name])
      expect(audience.events.last).to have_attributes(kind: 'download', user_id: administrator.id, contacts_count: 1, format: 'csv')
    end

    it 'defuses formulas in the downloaded cells' do
      contact_with_label('abc', name: '=HYPERLINK("http://x","y")')

      post "#{base}/#{audience.id}/export", params: { columns: %w[name] }, headers: administrator.create_new_auth_token, as: :json

      rows = CSV.parse(response.body.delete_prefix(Audiences::ExportService::BOM))
      expect(rows.second).to eq([%('=HYPERLINK("http://x","y"))])
    end

    it 'refuses an audience over the limit' do
      stub_const('Audience::MAX_CONTACTS', 0)
      contact_with_label('abc')

      post "#{base}/#{audience.id}/export", headers: administrator.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(audience.events).to be_empty
    end

    it 'is only for administrators and managers' do
      post "#{base}/#{audience.id}/export", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'the patient birthday condition' do
    let(:birthday_rule) { [{ attribute_key: 'patient_birthday', filter_operator: 'equal_to', values: ['today'], query_operator: nil }] }

    it 'counts the contacts whose patient has a birthday today' do
      contact = contact_with_label('abc')
      create(:patient, account: account, contact: contact, birth_date: Date.new(1990, 12, 7))
      contact_with_label('abc')

      travel_to(Time.find_zone('America/Sao_Paulo').local(2026, 12, 7, 12)) do
        post "#{base}/preview", params: { rule: birthday_rule }, headers: agent.create_new_auth_token, as: :json
      end

      expect(response.parsed_body['contacts_count']).to eq(1)
    end

    it 'is refused to a member without access to the patient data' do
      allow(Contacts::PiiMasker).to receive(:restricted?).and_return(true)

      post "#{base}/preview", params: { rule: birthday_rule }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      post base, params: { name: 'Aniversariantes', kind: 'dynamic', exclusion: birthday_rule }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      post "#{base}/preview", params: { rule: abc_rule }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
    end
  end
end
