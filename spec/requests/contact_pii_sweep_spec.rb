require 'rails_helper'

# Safety net for every account endpoint, present and future: a restricted user (no `contacts.view_pii`)
# never gets the patient's full phone, e-mail, surname or real photo back from a GET.
RSpec.describe 'Restricted user GET sweep', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:user) { create(:user, account: account, role: :agent) }
  let(:contact) do
    create(:contact, account: account, name: 'Maria da Silvestre', phone_number: '+5511987654321', email: 'maria.silvestre@example.com',
                     identifier: 'patient-ident-77')
  end
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5511987654321') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox, assignee: user) }
  let!(:message) { create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, message_type: :incoming) }
  let(:headers) { user.create_new_auth_token }
  let(:leaks) { ['987654321', '98765-4321', '98765 4321', 'Silvestre', 'maria.silvestre', 'patient-ident-77', real_photo_path] }
  let(:real_photo_path) { contact.reload.avatar_url.sub(%r{\Ahttps?://[^/]+}, '') }

  let(:ids) do
    {
      'account_id' => account.id, 'contact_id' => contact.id, 'conversation_id' => conversation.display_id, 'inbox_id' => inbox.id,
      'message_id' => message.id, 'q' => 'Maria'
    }
  end

  before do
    create(:inbox_member, user: user, inbox: inbox)
    contact.avatar.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
    account.account_users.find_by(user: user).update!(
      access_profile: create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
    )
  end

  # Routes that stream files instead of JSON: blocked or out of reach for the restricted user.
  def skipped_routes
    %w[api/v1/accounts/conversations#transcript_pdf]
  end

  def account_get_routes
    Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.sub('(.:format)', '')
      next unless route.verb == 'GET' && path.match?(%r{\A/api/v[12]/accounts/:account_id})
      next if skipped_routes.include?("#{route.defaults[:controller]}##{route.defaults[:action]}")

      [path, route.defaults[:controller]]
    end.uniq
  end

  def fill(path, controller)
    id = { 'contacts' => contact.id, 'conversations' => conversation.display_id, 'inboxes' => inbox.id, 'messages' => message.id }
    path.gsub(/:(\w+)/) { ids[Regexp.last_match(1)] || id[controller.to_s.split('/').last] || contact.id }
  end

  it 'never returns the patient data in full' do
    reached = []
    account_get_routes.each do |path, controller|
      url = fill(path, controller)
      get url, params: { q: 'Maria' }, headers: headers
      next unless response.media_type == 'application/json'

      reached << path if response.successful?
      leaks.each { |leak| expect(response.body).not_to include(leak), "#{url} leaked #{leak}" }
    end

    expect(reached).to include('/api/v1/accounts/:account_id/contacts/:id', '/api/v1/accounts/:account_id/conversations/:id',
                               '/api/v1/accounts/:account_id/conversations/:conversation_id/messages',
                               '/api/v1/accounts/:account_id/contacts/search', '/api/v1/accounts/:account_id/conversations')
  end

  it 'returns everything to an agent without a profile' do
    account.account_users.find_by(user: user).update!(access_profile: nil)

    get "/api/v1/accounts/#{account.id}/contacts/#{contact.id}", headers: headers

    expect(response.parsed_body['payload']).to include('name' => 'Maria da Silvestre', 'phone_number' => '+5511987654321')
  end
end
