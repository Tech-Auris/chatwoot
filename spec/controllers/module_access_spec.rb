require 'rails_helper'

# Perfis de acesso, menus visíveis: a module turned off in the member's profile is closed on the
# server too, not only hidden from the sidebar.
RSpec.describe 'Module access by access profile', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, management_menu_enabled: true) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:v1) { "/api/v1/accounts/#{account.id}" }
  let(:v2) { "/api/v2/accounts/#{account.id}" }

  def restrict(user, *capabilities)
    profile = create(:access_profile, account: account, base_role: :agent, permissions: capabilities.index_with(false))
    account.account_users.find_by(user: user).update!(access_profile: profile)
  end

  def call(user, (verb, path, params))
    public_send(verb, path, params: params, headers: user.create_new_auth_token, as: :json)
    response.status
  end

  module_requests = {
    'module.home' => ->(_v1, v2) { [[:get, "#{v2}/home"], [:get, "#{v2}/home/section", { name: 'resumo' }], [:get, "#{v2}/home/drilldown"]] },
    'module.tickets' => ->(v1, _v2) { [[:get, "#{v1}/tickets"]] },
    'module.patients' => ->(v1, _v2) { [[:get, "#{v1}/patients"], [:get, "#{v1}/quotes"]] },
    'module.erp_agenda' => ->(v1, _v2) { [[:get, "#{v1}/agenda"]] },
    'module.financial' => ->(v1, _v2) { [[:get, "#{v1}/receivables"]] },
    'module.virtual_clinic' => ->(_v1, v2) { [[:get, "#{v2}/virtual_clinic/config"], [:get, "#{v2}/virtual_clinic/status"]] },
    'module.funnel' => ->(v1, _v2) { [[:get, "#{v1}/funnel"], [:get, "#{v1}/pipelines/0/board"]] },
    'module.contacts' => lambda { |v1, _v2|
      [[:get, "#{v1}/contacts"], [:get, "#{v1}/contacts/search", { q: 'maria' }], [:get, "#{v1}/contacts/active"],
       [:post, "#{v1}/contacts/filter", { payload: [] }], [:get, "#{v1}/custom_filters", { filter_type: 'contact' }]]
    },
    'module.marketing' => ->(v1, _v2) { [[:get, "#{v1}/audiences"]] }
  }

  module_requests.each do |capability, requests|
    context "with #{capability} off in the profile" do
      it 'answers 401 to the member and keeps serving administrators and members without a profile' do
        plain_agent = create(:user, account: account, role: :agent)
        restrict(agent, capability)

        requests.call(v1, v2).each do |request|
          expect(call(agent, request)).to eq(401), "#{request} answered #{response.status} to the restricted member"
          expect(call(administrator, request)).not_to eq(401), "#{request} answered 401 to the administrator"
          expect(call(plain_agent, request)).not_to eq(401), "#{request} answered 401 to an agent without a profile"
        end
      end
    end
  end

  it 'serves the administrator the module pages' do
    expect(call(administrator, [:get, "#{v2}/home"])).to eq(200)
    expect(call(administrator, [:get, "#{v1}/contacts"])).to eq(200)
    expect(call(administrator, [:get, "#{v1}/funnel"])).to eq(200)
    expect(call(administrator, [:get, "#{v1}/audiences"])).to eq(200)
    expect(call(administrator, [:get, "#{v2}/virtual_clinic/config"])).to eq(200)
  end

  context 'with the Contatos menu off' do
    let(:inbox) { create(:inbox, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox) }
    let(:contact) { conversation.contact }

    before do
      create(:inbox_member, user: agent, inbox: inbox)
      restrict(agent, 'module.contacts')
    end

    it 'keeps the contact panel of a conversation the member sees' do
      expect(call(agent, [:get, "#{v1}/contacts/#{contact.id}"])).to eq(200)
      expect(call(agent, [:patch, "#{v1}/contacts/#{contact.id}", { city: 'Recife' }])).to eq(200)
      expect(call(agent, [:get, "#{v1}/contacts/#{contact.id}/conversations"])).to eq(200)
      expect(call(agent, [:get, "#{v1}/conversations/#{conversation.display_id}"])).to eq(200)
    end

    it 'refuses a contact with no conversation the member sees' do
      other = create(:contact, account: account)
      create(:conversation, account: account, contact: other)

      expect(call(agent, [:get, "#{v1}/contacts/#{other.id}"])).to eq(401)
      expect(call(administrator, [:get, "#{v1}/contacts/#{other.id}"])).to eq(200)
    end

    it 'keeps the conversation folders' do
      expect(call(agent, [:get, "#{v1}/custom_filters", { filter_type: 'conversation' }])).to eq(200)
    end
  end

  context 'with the Funil menu off' do
    before { restrict(agent, 'module.funnel') }

    it 'keeps what the conversation panel uses: the pipeline names and the funnel stages' do
      expect(call(agent, [:get, "#{v1}/pipelines"])).to eq(200)
      expect(call(agent, [:get, "#{v1}/funnel_stages"])).to eq(200)
    end
  end

  # Every route of a module goes through a controller that declares the module capability, so a
  # new endpoint of the module cannot stay open by accident.
  describe 'route coverage' do
    {
      'module.home' => %r{^/api/v2/accounts/:account_id/home},
      'module.tickets' => %r{^/api/v1/accounts/:account_id/tickets},
      'module.patients' => %r{^/api/v1/accounts/:account_id/(patients|quotes)},
      'module.erp_agenda' => %r{^/api/v1/accounts/:account_id/agenda},
      'module.financial' => %r{^/api/v1/accounts/:account_id/receivables},
      'module.virtual_clinic' => %r{^/api/v2/accounts/:account_id/virtual_clinic/},
      'module.funnel' => %r{^/api/v1/accounts/:account_id/(funnel(\(|/)|pipelines(\(|/:id)|pipelines/:pipeline_id/stages)},
      'module.contacts' => %r{^/api/v1/accounts/:account_id/(contacts(\(|/(search|active|filter)\()|custom_filters)},
      'module.marketing' => %r{^/api/v1/accounts/:account_id/audiences}
    }.each do |capability, path|
      it "routes every #{capability} endpoint through a controller that requires it" do
        controllers = Rails.application.routes.routes.filter_map do |route|
          route.defaults[:controller] if route.path.spec.to_s.match?(path)
        end.uniq

        expect(controllers).not_to be_empty
        controllers.each do |controller|
          klass = "#{controller}_controller".camelize.constantize
          expect(klass.try(:required_capabilities)).to include(capability), "#{klass} does not require #{capability}"
        end
      end
    end
  end
end
